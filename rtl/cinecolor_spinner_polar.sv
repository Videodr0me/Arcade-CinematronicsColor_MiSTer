// ============================================================================
// Ten-step vectoring CORDIC for Circular and Directional stick control.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Pulse launch for one clock while idle (busy low) to start a 10-cycle
// conversion; holding launch high reloads stage 0. angle_cw is valid on the
// cycle done is high, and restart aborts any active conversion.
// ============================================================================

`default_nettype none

module cinecolor_spinner_polar (
	input wire clk, restart, launch,
	// Magnitudes of signed eight-bit axes range from 0 through 128.
	input  wire  [8:0]  abs_x, abs_y,
	input  wire         x_neg, y_neg,
	output logic        busy = 1'b0,
	output wire         done,
	output logic [15:0] angle_cw
);
	// One turn is 65536 units. Entry n is round(atan(2^-n) * 65536 / (2*pi)).
	function automatic logic [15:0] cordic_atan(input logic [3:0] stg);
		begin
			case (stg)
				4'd0:    cordic_atan = 16'd8192;
				4'd1:    cordic_atan = 16'd4836;
				4'd2:    cordic_atan = 16'd2555;
				4'd3:    cordic_atan = 16'd1297;
				4'd4:    cordic_atan =  16'd651;
				4'd5:    cordic_atan =  16'd326;
				4'd6:    cordic_atan =  16'd163;
				4'd7:    cordic_atan =   16'd81;
				4'd8:    cordic_atan =   16'd41;
				default: cordic_atan =   16'd20;
			endcase
		end
	endfunction

	logic         [3:0] cordic_stage =   4'd0;
	logic               cordic_x_neg =   1'b0;
	logic               cordic_y_neg =   1'b0;
	logic         [8:0] cordic_ax    =   9'd0;
	logic         [8:0] cordic_ay    =   9'd0;
	logic signed [14:0] cordic_x     = 15'sd0;
	logic signed [14:0] cordic_y     = 15'sd0;
	logic signed [16:0] cordic_ang   = 17'sd0;

	logic signed [14:0] next_x, next_y;
	logic signed [16:0] next_ang;
	logic        [15:0] quad_ang;
	always_comb begin
		next_x   = cordic_x;
		next_y   = cordic_y;
		next_ang = cordic_ang;
		if (cordic_y > 0) begin
			next_x   = cordic_x + (cordic_y >>> cordic_stage);
			next_y   = cordic_y - (cordic_x >>> cordic_stage);
			next_ang = cordic_ang + $signed({1'b0, cordic_atan(cordic_stage)});
		end else if (cordic_y < 0) begin
			next_x   = cordic_x - (cordic_y >>> cordic_stage);
			next_y   = cordic_y + (cordic_x >>> cordic_stage);
			next_ang = cordic_ang - $signed({1'b0, cordic_atan(cordic_stage)});
		end

		if (cordic_ay == 9'd0)
			quad_ang = 16'd0;
		else if (cordic_ax == 9'd0)
			quad_ang = 16'd16384;
		else if (cordic_ax == cordic_ay)
			quad_ang = 16'd8192;
		else if (next_ang < 0)
			quad_ang = 16'd0;
		else if (next_ang > 17'sd16384)
			quad_ang = 16'd16384;
		else
			quad_ang = next_ang[15:0];

		// angle_cw increases clockwise on screen: 0=Right, 16384=Down, 32768=Left, 49152=Up.
		case ({cordic_y_neg, cordic_x_neg})
			2'b00:   angle_cw = quad_ang;
			2'b01:   angle_cw = 16'd32768 - quad_ang;
			2'b11:   angle_cw = 16'd32768 + quad_ang;
			default: angle_cw = 16'd0 - quad_ang;
		endcase
	end

	assign done = busy && !restart && (cordic_stage == 4'd9);

	always_ff @(posedge clk) begin
		if (restart) begin
			busy         <= 1'b0;
			cordic_stage <= 4'd0;
		end else if (launch) begin
			cordic_ax    <= abs_x;
			cordic_ay    <= abs_y;
			cordic_x     <= $signed({1'b0, abs_x, 5'd0});
			cordic_y     <= $signed({1'b0, abs_y, 5'd0});
			cordic_ang   <= 17'sd0;
			cordic_x_neg <= x_neg;
			cordic_y_neg <= y_neg;
			cordic_stage <= 4'd0;
			busy         <= 1'b1;
		end else if (busy) begin
			cordic_x   <= next_x;
			cordic_y   <= next_y;
			cordic_ang <= next_ang;
			if (done) busy <= 1'b0;
			else cordic_stage <= cordic_stage + 4'd1;
		end
	end
endmodule

`default_nettype wire
