// ============================================================================
// Dual-port (vfb_curve_rom_dp) and single-port (vfb_curve_rom_sp) M10K curve ROMs
// initialized at elaboration from vfb_curve_pkg::curve_value.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Each enabled read returns one registered ROM value per address port (1 ce cycle).
// ============================================================================

`default_nettype none

module vfb_curve_rom_dp #(
	parameter integer ADDR_W =  8,
	parameter integer DATA_W = 15,
	parameter int     CURVE  = vfb_curve_pkg::FLUX_LINEAR
) (
	input  wire               clk,
	input  wire               ce,
	input  wire  [ADDR_W-1:0] addr_a,
	input  wire  [ADDR_W-1:0] addr_b,
	output logic [DATA_W-1:0] q_a,
	output logic [DATA_W-1:0] q_b
);
	localparam int DEPTH = 1 << ADDR_W;
	(* romstyle = "M10K" *) logic [DATA_W-1:0] rom [0:DEPTH-1];
	initial begin
		for (int i = 0; i < DEPTH; i = i + 1)
			rom[i] = DATA_W'(vfb_curve_pkg::curve_value(CURVE, i));
	end
	always_ff @(posedge clk) begin
		if (ce) begin
			q_a <= rom[addr_a];
			q_b <= rom[addr_b];
		end
	end
endmodule

module vfb_curve_rom_sp #(
	parameter integer ADDR_W = 10,
	parameter integer DATA_W =  8,
	parameter int     CURVE  = vfb_curve_pkg::FLUX_ENCODE
) (
	input  wire               clk,
	input  wire               ce,
	input  wire  [ADDR_W-1:0] addr,
	output logic [DATA_W-1:0] q
);
	localparam int DEPTH = 1 << ADDR_W;
	(* romstyle = "M10K" *) logic [DATA_W-1:0] rom [0:DEPTH-1];
	initial begin
		for (int i = 0; i < DEPTH; i = i + 1)
			rom[i] = DATA_W'(vfb_curve_pkg::curve_value(CURVE, i));
	end
	always_ff @(posedge clk) begin
		if (ce) q <= rom[addr];
	end
endmodule

`default_nettype wire
