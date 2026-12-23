// ============================================================================
// Phosphor timing.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The renderer's calibrated age step is 1.53104 ms (19138 ticks at 50 MHz / 4
// or 191380 clocks at 125 MHz). The first EOF sets the reference at age zero.
// In EOF+VBL and EOF-only modes, the nominal 38.15 Hz interval (26.21 ms)
// exceeds the 22.20 ms threshold for the maximum age of 15.
// VBL-only mode measures intervals between display-swap requests.
// ============================================================================

`default_nettype none

module vfb_phosphor_timing #(
	parameter [15:0]  AGE_QUANTUM_CLKS     =  16'd19138,
	parameter [17:0]  SYS_AGE_QUANTUM_CLKS = 18'd191380,
	parameter integer BUFFER_COUNT         = vfb_layout_pkg::VFB_BUFFER_COUNT,
	parameter integer BUF_IDX_W            = $clog2(BUFFER_COUNT)
) (
	input  wire  clk_source,
	input  wire  clk_sys,
	input  wire  reset_source,
	input  wire  reset_sys,
	input  wire  frame_done,  // clk_source

	// Frame-end and swap tracking (clk_sys)
	input wire                  draw_frame_end,
	input wire  [3:0]           eof_frame_age_popped,
	input wire  [BUF_IDX_W-1:0] buf_draw,
	input wire                  vbl_swap_req,
	input wire  [1:0]           BUFFER_MODE,

	// Composition age lookup (clk_sys); carry latches on compose_req rising edge.
	input  wire                  compose_req,
	input  wire  [BUF_IDX_W-1:0] compose_buf,
	input  wire                  clear_skipped_age,
	input  wire                  raw_frame_dropped,
	input  wire  [BUF_IDX_W-1:0] raw_frame_dropped_buf,
	output logic [3:0]           compose_frame_age,

	// Source-domain EOF interval age (clk_source)
	output logic [3:0] completed_frame_age
);

	import vfb_layout_pkg::*;

	localparam [15:0] DEFAULT_TICK_CLKS     = (AGE_QUANTUM_CLKS == 16'd0) ? 16'd1
	                                                                      : AGE_QUANTUM_CLKS;
	localparam [15:0] AGE_HALF_QUANTUM      = DEFAULT_TICK_CLKS >> 1;
	localparam [17:0] SYS_DEFAULT_TICK_CLKS = (SYS_AGE_QUANTUM_CLKS == 18'd0) ?
	                                          18'd1 :
	                                          SYS_AGE_QUANTUM_CLKS;
	localparam [17:0] SYS_HALF_QUANTUM      = SYS_DEFAULT_TICK_CLKS >> 1;

	// Measure EOF intervals directly in rounded decay-age units, capped at 15.
	// Calculate this metadata in clk_source before writing the EOF token.
	logic  [1:0] source_divider;
	logic        frame_done_q;
	logic        have_eof_reference;
	logic [15:0] eof_age_tick_count;
	logic  [3:0] eof_elapsed_age;
	wire         frame_done_rise     = frame_done && !frame_done_q;
	assign       completed_frame_age = have_eof_reference ? eof_elapsed_age : 4'd0;

	always_ff @(posedge clk_source) begin
		if (reset_source) begin
			source_divider     <= 2'd0;
			frame_done_q       <= 1'b0;
			have_eof_reference <= 1'b0;
			eof_age_tick_count <= AGE_HALF_QUANTUM;
			eof_elapsed_age    <= 4'd0;
		end else begin
			frame_done_q   <= frame_done;
			source_divider <= source_divider + 2'd1;

			if (frame_done_rise) begin
				have_eof_reference <= 1'b1;
				eof_age_tick_count <= AGE_HALF_QUANTUM;
				eof_elapsed_age    <= 4'd0;
			end else if ((source_divider == 2'd3) && have_eof_reference) begin
				if (eof_age_tick_count >= DEFAULT_TICK_CLKS - 16'd1) begin
					eof_age_tick_count <= 16'd0;
					if (eof_elapsed_age != 4'd15) eof_elapsed_age <= eof_elapsed_age + 4'd1;
				end else begin
					eof_age_tick_count <= eof_age_tick_count + 16'd1;
				end
			end
		end
	end

	logic [3:0] buf_frame_age [0:BUFFER_COUNT-1];
	// Carry dropped-frame age into the next composition, saturating at 15.
	logic        compose_req_q;
	logic [3:0]  skipped_frame_age;
	logic [3:0]  compose_age_carry;

	logic        have_vbl_reference;
	logic [17:0] vbl_age_tick_count;
	logic [3:0]  vbl_elapsed_age;
	logic [1:0]  buffer_mode_q = EOF_VBL;

	always_ff @(posedge clk_sys) buffer_mode_q <= BUFFER_MODE;

	function automatic [3:0] saturating_age_sum(
		input logic [3:0] lhs,
		input logic [3:0] rhs
	);
		logic [4:0] sum;
		begin
			sum                = {1'b0, lhs} + {1'b0, rhs};
			saturating_age_sum = (sum > 5'd15) ? 4'd15 : sum[3:0];
		end
	endfunction

	wire [3:0] dropped_frame_age = buf_frame_age[raw_frame_dropped_buf];

	assign compose_frame_age = saturating_age_sum(buf_frame_age[compose_buf], compose_age_carry);

	always_ff @(posedge clk_sys) begin
		if (reset_sys) begin
			compose_req_q      <= 1'b0;
			skipped_frame_age  <= 4'd0;
			compose_age_carry  <= 4'd0;
			have_vbl_reference <= 1'b0;
			vbl_age_tick_count <= SYS_HALF_QUANTUM;
			vbl_elapsed_age    <= 4'd0;
			for (int i = 0; i < BUFFER_COUNT; i++) begin
				buf_frame_age[i] <= 4'd0;
			end
		end else begin
			compose_req_q <= compose_req;

			// VBL-only mode measures elapsed age between display-swap requests.
			if (buffer_mode_q != VBL_ONLY) begin
				have_vbl_reference <= 1'b0;
				vbl_age_tick_count <= SYS_HALF_QUANTUM;
				vbl_elapsed_age    <= 4'd0;
			end else if (vbl_swap_req) begin
				have_vbl_reference <= 1'b1;
				vbl_age_tick_count <= SYS_HALF_QUANTUM;
				vbl_elapsed_age    <= 4'd0;
			end else if (have_vbl_reference &&
			             (vbl_age_tick_count >= SYS_DEFAULT_TICK_CLKS - 18'd1)) begin
				vbl_age_tick_count <= 18'd0;
				if (vbl_elapsed_age != 4'd15) vbl_elapsed_age <= vbl_elapsed_age + 4'd1;
			end else if (have_vbl_reference) begin
				vbl_age_tick_count <= vbl_age_tick_count + 18'd1;
			end

			if (compose_req && !compose_req_q) compose_age_carry <= skipped_frame_age;

			// Re-enabling decay starts a new history from the displayed frame.
			if (clear_skipped_age) begin
				skipped_frame_age <= 4'd0;
			end else if (compose_req && !compose_req_q) begin
				skipped_frame_age <= raw_frame_dropped ? dropped_frame_age : 4'd0;
			end else if (raw_frame_dropped) begin
				skipped_frame_age <= saturating_age_sum(skipped_frame_age, dropped_frame_age);
			end

			if (draw_frame_end) begin
				if (buffer_mode_q == VBL_ONLY)
					buf_frame_age[buf_draw] <= have_vbl_reference ? vbl_elapsed_age : 4'd0;
				else
					buf_frame_age[buf_draw] <= eof_frame_age_popped;
			end
		end
	end
endmodule

`default_nettype wire
