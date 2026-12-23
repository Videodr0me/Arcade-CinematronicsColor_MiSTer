// ============================================================================
// Wells-Gardner 6100 color XY monitor calibration ROM.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// RGB vertices combine camera measurements with estimated aperture curves and are
// evaluated with tetrahedral interpolation in RGB code space (3 ce_pix cycles latency).
// ============================================================================

`default_nettype none

module vfb_wg6100_rom (
	input  wire         clk_sys,
	input  wire         ce_pix,
	input  wire  [23:0] rgb_in,
	output wire  [23:0] rgb_out
);
	// Nine calibration points per axis, at codes 0, 32, ... 256. The virtual
	// endpoint gives the last cell the same slope and width as every other cell.
	// Each seven-digit hex entry packs three 9-bit channels in bits 26:0. Bit 27 is zero.
	// The 8 x 8 x 8 cell origins use indices 0..7 on each axis and fit in base_rom
	// at eight bits per channel. Index 8 supplies the upper edge of the last cell.
	logic [27:0] vertex [0:728];

	// An edge is the change in output RGB over one 32-code input interval.
	// All calibrated differences fit seven signed bits (-29 through +50).
	function automatic logic [20:0] edge_rgb(input int origin, input int stride);
		for (int c = 0; c < 3; c++)
			edge_rgb[c*7 +: 7] = 7'(vertex[origin+stride][c*9 +: 9] - vertex[origin][c*9 +: 9]);
	endfunction

	(* romstyle = "M10K" *) logic [23:0] base_rom [0:511];
	(* romstyle = "M10K" *) logic [20:0] red_edge_rom [0:2047];
	(* romstyle = "M10K" *) logic [20:0] green_edge_rom [0:2047];
	(* romstyle = "M10K" *) logic [20:0] blue_edge_rom [0:2047];

	initial begin
		$readmemh("rtl/videodr0me_fb/wg6100_vertices.hex", vertex);
		for (int i = 0; i < 512; i++) begin
			int origin;
			origin      = (i >> 6) * 81 + ((i >> 3) & 7) * 9 + (i & 7);
			base_rom[i] = {vertex[origin][25:18], vertex[origin][16:9], vertex[origin][7:0]};
			for (int side = 0; side < 4; side++) begin
				red_edge_rom[i*4+side]   = edge_rgb(origin + (side >> 1)*9  + (side & 1),   81);
				green_edge_rom[i*4+side] = edge_rgb(origin + (side >> 1)*81 + (side & 1),    9);
				blue_edge_rom[i*4+side]  = edge_rgb(origin + (side >> 1)*81 + (side & 1)*9,  1);
			end
		end
	end

	wire [8:0] cell_index = {rgb_in[23:21], rgb_in[15:13], rgb_in[7:5]};
	wire [4:0] frac_r     = rgb_in[20:16];
	wire [4:0] frac_g     = rgb_in[12:8];
	wire [4:0] frac_b     = rgb_in[4:0];

	// Step along axes in descending fractional order. A tie uses R, G, B order.
	// An edge starts one grid point higher on each axis already traversed.
	wire r_before_g = frac_r >= frac_g;
	wire r_before_b = frac_r >= frac_b;
	wire g_before_b = frac_g >= frac_b;

	logic [23:0] base_a1, base_a2;
	logic [20:0] red_edge_a1, green_edge_a1, blue_edge_a1;
	logic [4:0]  frac_r_a1,   frac_g_a1,     frac_b_a1;
	logic [20:0] green_edge_a2, blue_edge_a2;
	logic [4:0]  frac_g_a2,     frac_b_a2;
	always_ff @(posedge clk_sys) begin
		if (ce_pix) begin
			base_a1       <= base_rom[cell_index];
			red_edge_a1   <= red_edge_rom[{cell_index, !r_before_g, !r_before_b}];
			green_edge_a1 <= green_edge_rom[{cell_index, r_before_g, !g_before_b}];
			blue_edge_a1  <= blue_edge_rom[{cell_index, r_before_b, g_before_b}];
			frac_r_a1     <= frac_r;
			frac_g_a1     <= frac_g;
			frac_b_a1     <= frac_b;

			base_a2       <= base_a1;
			green_edge_a2 <= green_edge_a1;
			blue_edge_a2  <= blue_edge_a1;
			frac_g_a2     <= frac_g_a1;
			frac_b_a2     <= frac_b_a1;
		end
	end

	genvar c;
	generate for (c = 0; c < 3; c = c + 1) begin : channel
		logic signed [12:0] delta_r_a2;
		wire  signed [12:0] delta_g = $signed(green_edge_a2[c*7 +: 7]) * $signed({1'b0, frac_g_a2});
		wire  signed [12:0] delta_b = $signed(blue_edge_a2[c*7 +: 7]) * $signed({1'b0, frac_b_a2});
		logic signed [14:0] base_red_a3;
		logic signed [13:0] green_blue_a3;
		always_ff @(posedge clk_sys) begin
			if (ce_pix) begin
				delta_r_a2    <= $signed(red_edge_a1[c*7 +: 7]) * $signed({1'b0, frac_r_a1});
				base_red_a3   <= $signed({2'b00, base_a2[c*8 +: 8], 5'd16}) + 15'(delta_r_a2);
				green_blue_a3 <= 14'(delta_g) + 14'(delta_b);
			end
		end

		// The calibrated vertices preserve the peak input gun, including ties.
		// Their weighted sum stays within the input peak for every tetrahedron.
		wire   signed [14:0] rounded           = base_red_a3 + 15'(green_blue_a3);
		assign               rgb_out[c*8 +: 8] = rounded[12:5];
	end endgenerate
endmodule

`default_nettype wire
