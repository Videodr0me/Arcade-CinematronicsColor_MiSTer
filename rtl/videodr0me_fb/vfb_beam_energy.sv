// ============================================================================
// Map RGB444, calibrated beam steps and dot duration to RGB555 (4-clock latency).
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Delays coordinates, native color, and beam flags by four clocks to align with energy_out.
// ============================================================================

`default_nettype none

module vfb_beam_energy (
	input  wire                clk, reset,
	input  wire          [1:0] mode,
	// Signed Q4.19 velocity components. One unit is 36/51 DAC units per CCPU clock.
	input  wire signed  [22:0] step_x, step_y,
	input  wire         [10:0] x_in,   y_in,
	input  wire         [11:0] color_in,
	input  wire          [7:0] dot_ticks_in,
	input  wire                dot_in, dwell_in, beam_in, eof_in, stroke_start_in,
	output wire         [10:0] x_out, y_out,
	output wire         [14:0] energy_out,
	output wire         [11:0] color_out,
	output wire                dot_out, dwell_out, beam_out, eof_out, stroke_start_out
);
	import vfb_control_pkg::*;

	typedef struct packed {
		logic [10:0] x, y;
		logic [11:0] color;
		logic        dot, dwell, beam, eof, stroke_start;
	} sample_t;
	sample_t    sample_q [0:3];
	logic [1:0] mode_q = VELOCITY_0125;
	always_ff @(posedge clk) mode_q <= mode;

	logic [22:0] abs_x, abs_y, rounded_x, rounded_y;
	logic [14:0] major_step, minor_step;
	logic [21:0] axis_norm, diagonal_norm, speed_q16, rounded_speed;
	logic [15:0] dot_prod;
	logic        stationary_q;
	always_comb begin
		abs_x         = step_x[22] ? -$unsigned(step_x) : $unsigned(step_x);
		abs_y         = step_y[22] ? -$unsigned(step_y) : $unsigned(step_y);
		rounded_x     = abs_x + 23'd128;
		rounded_y     = abs_y + 23'd128;
		major_step    = rounded_x[22:8] > rounded_y[22:8] ? rounded_x[22:8] : rounded_y[22:8];
		minor_step    = rounded_x[22:8] > rounded_y[22:8] ? rounded_y[22:8] : rounded_x[22:8];
		axis_norm     = ({7'd0, major_step} << 6) + ({7'd0, minor_step} << 3);
		diagonal_norm = ({7'd0, major_step} << 6) - ({7'd0, major_step} << 3) +
		                ({7'd0, minor_step} << 5) + {7'd0, minor_step};
		rounded_speed = speed_q16 + 22'd128;
		// The Cinematronics vector timer provides the dot dwell duration and the draw time
		// used to calculate beam speed from the vector displacement.
		// Stationary dot gain approximates 1 + 0.33 * (T / 32) -> (169 * T + 32) >> 6
		// in Q8 excess units above unity (169 / 16384 = 0.010315 vs 0.33 / 32 = 0.0103125).
		dot_prod = ({8'd0, dot_ticks_in} << 7) + ({8'd0, dot_ticks_in} << 5) +
		           ({8'd0, dot_ticks_in} << 3) + {8'd0, dot_ticks_in} + 16'd32;
	end

	// At the reference speed of 36/51 DAC units per CCPU clock, the norm is
	// 2^17 and the rounded speed code k is 512. Gain uses Q8, with 256 for 1x.
	// Below 512, k indexes the selected velocity curve. Full gain is 4x for
	// k <= 128 and 512/k above it. The selected mode scales the excess over 1x.
	// Stationary dots use timer dwell gain (dot_ticks_in) even with Beam Velocity off.
	(* romstyle = "M10K" *) logic [8:0] gain_rom [0:2047];
	initial begin
		for (int m = 0; m < 4; m++) begin
			for (int k = 0; k < 512; k++) begin
				int full_q8, extra_q8, scaled;
				full_q8  = (k <= 128) ? 1024 : ((131072 + k / 2) / k);
				extra_q8 = full_q8 - 256;
				case (m[1:0])
					VELOCITY_0125: scaled = (extra_q8 + 4) / 8;
					VELOCITY_025:  scaled = (extra_q8 + 2) / 4;
					VELOCITY_033:  scaled = (extra_q8 * 33 + 50) / 100;
					default:       scaled = 0;
				endcase
				gain_rom[m * 512 + k] = (scaled > 511) ? 9'd511 : 9'(scaled);
			end
		end
	end

	logic  [8:0] gain_lut_q;
	logic        gain_unity_q;
	logic  [8:0] dot_gain_s1, dot_gain_s2, gain_idx_q;
	wire  [10:0] gain_rom_addr  = {mode_q, rounded_speed[16:8]};
	wire   [8:0] vel_gain_idx   = gain_unity_q ? 9'd0 : gain_lut_q;
	wire   [8:0] final_gain_idx = sample_q[1].dot ? dot_gain_s2 : vel_gain_idx;

	// Keep registered ROM reads free of reset and data selection so Quartus infers M10K.
	always_ff @(posedge clk) gain_lut_q <= gain_rom[gain_rom_addr];

	// Four sample registers align coordinates, color, flags and EOF with deposits_q:
	//   stage 0: speed_q16 (Q5.17 norm), stationary_q, dot_gain_s1
	//   stage 1: gain_lut_q (ROM), gain_unity_q, dot_gain_s2
	//   stage 2: gain_idx_q (selects dot dwell vs moving-stroke velocity gain)
	//   stage 3: deposits_q (ROM)
	always_ff @(posedge clk) begin
		if (reset) begin
			for (int i = 0; i < 4; i++) sample_q[i] <= '0;
			speed_q16    <= 22'd0;
			stationary_q <=  1'b1;
			gain_unity_q <=  1'b1;
			dot_gain_s1  <=  9'd0;
			dot_gain_s2  <=  9'd0;
			gain_idx_q   <=  9'd0;
		end else begin
			sample_q[0] <= '{
				x:   x_in,   y:     y_in,     color: color_in,
				dot: dot_in, dwell: dwell_in, beam:  beam_in,
				eof: eof_in, stroke_start: stroke_start_in
			};
			for (int i = 1; i < 4; i++) sample_q[i] <= sample_q[i-1];
			speed_q16    <= axis_norm > diagonal_norm ? axis_norm : diagonal_norm;
			stationary_q <= step_x == 23'sd0 && step_y == 23'sd0;
			dot_gain_s1  <= dot_prod[15] ? 9'd511 : dot_prod[14:6];
			gain_unity_q <= stationary_q || rounded_speed >= 22'd131072;
			dot_gain_s2  <= dot_gain_s1;
			gain_idx_q   <= final_gain_idx;
		end
	end

	// Each ROM row gives the 5-bit channel deposit for all 16 native 4-bit DAC codes at gain
	// (256+i)/256 (1.000x at i=0 up to 2.996x at i=511), rounded half-up and saturated at 31.
	(* romstyle = "M10K" *) logic [79:0] deposit_rom [0:511];
	initial begin
		for (int i = 0; i < 512; i++) begin
			logic [79:0] row;
			int          val;
			for (int n = 0; n < 16; n++) begin
				val           = (n * (256 + i) + 128) / 256;
				row[n*5 +: 5] = (val > 31) ? 5'd31 : 5'(val);
			end
			deposit_rom[i] = row;
		end
	end

	logic [79:0] deposits_q;
	always_ff @(posedge clk) deposits_q <= deposit_rom[gain_idx_q];

	genvar gun;
	generate for (gun = 0; gun < 3; gun++) begin : select_gun
		wire   [3:0] native                 = sample_q[3].color[gun*4 +: 4];
		assign       energy_out[gun*5 +: 5] = native == 4'd0 ? 5'd0 : deposits_q[native*5 +: 5];
	end endgenerate

	assign x_out            = sample_q[3].x;
	assign y_out            = sample_q[3].y;
	assign color_out        = sample_q[3].color;
	assign dwell_out        = sample_q[3].dwell;
	assign dot_out          = sample_q[3].dot;
	assign beam_out         = sample_q[3].beam;
	assign stroke_start_out = sample_q[3].stroke_start;
	assign eof_out          = sample_q[3].eof;
endmodule

`default_nettype wire
