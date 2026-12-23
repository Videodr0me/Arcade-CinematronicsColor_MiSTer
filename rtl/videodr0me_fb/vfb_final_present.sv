// ============================================================================
// Final CRT presentation stage.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Framebuffer readout can include inter-frame phosphor decay.
// White spill supplies RGB888 after the primary, bloom and halo paths combine.
// This stage applies display color selection, channel effects and the slot mask.
//
// Pipeline:
//   A1-A3:   align native RGB and timing with the interpolated WG6100 color
//   C1:      blank or select native/WG6100 RGB
//   C2a-C2i: presentation color transform (RGB permutations, B/W, and
//            Flux 7-color tetrahedral gamma-2.2 interpolated cycling:
//            160 frames/step at 60 Hz, 320 frames/step at 120 Hz)
//   C3:      orientation-aware slot mask with bright-pixel gap closure
//   C4:      final output register
//
// RGB, sync, and blanking remain aligned through every stage.
// ============================================================================

`default_nettype none

module vfb_final_present (
	input  wire         clk_sys,
	input  wire         reset,
	input  wire         ce_pix,

	input  wire         color_space_wg6100_709,
	input  wire  [2:0]  presentation_color,
	input  wire  [1:0]  slot_mask_mode,
	input  wire         slot_mask_rows,
	input  wire         output_120hz,

	input  wire  [7:0]  VGA_R_IN,
	input  wire  [7:0]  VGA_G_IN,
	input  wire  [7:0]  VGA_B_IN,
	input  wire         VGA_HS_IN,
	input  wire         VGA_VS_IN,
	input  wire         VGA_HBLANK_IN,
	input  wire         VGA_VBLANK_IN,

	output logic [7:0]  VGA_R_OUT,
	output logic [7:0]  VGA_G_OUT,
	output logic [7:0]  VGA_B_OUT,
	output logic        VGA_HS_OUT,
	output logic        VGA_VS_OUT,
	output logic        VGA_HBLANK_OUT,
	output logic        VGA_VBLANK_OUT
);
	import vfb_control_pkg::*;

	logic       color_space_wg6100_709_q = 1'b0;
	logic [2:0] presentation_color_q     = CHANNEL_ORIGINAL;
	logic [1:0] slot_mask_mode_q         = SLOT_MASK_OFF;
	logic       slot_mask_rows_q         = 1'b0;
	logic       output_120hz_q           = 1'b0;
	always_ff @(posedge clk_sys) begin
		color_space_wg6100_709_q <= color_space_wg6100_709;
		presentation_color_q     <= presentation_color;
		slot_mask_mode_q         <= slot_mask_mode;
		slot_mask_rows_q         <= slot_mask_rows;
		output_120hz_q           <= output_120hz;
	end

	typedef struct packed {
		logic [7:0] r, g, b;
		logic       hs, vs, hblank, vblank;
	} pixel_t;

	pixel_t native_a1, native_a2, native_a3;
	always_ff @(posedge clk_sys) begin
		if (reset) begin
			native_a1 <= {24'd0, 4'b1111};
			native_a2 <= {24'd0, 4'b1111};
			native_a3 <= {24'd0, 4'b1111};
		end else if (ce_pix) begin
			native_a1 <= {VGA_R_IN, VGA_G_IN, VGA_B_IN, VGA_HS_IN, VGA_VS_IN,
			              VGA_HBLANK_IN, VGA_VBLANK_IN};
			native_a2 <= native_a1;
			native_a3 <= native_a2;
		end
	end

	wire [23:0] wg_rgb_a3;
	vfb_wg6100_rom wg6100_rom (
		.clk_sys(clk_sys),
		.ce_pix(ce_pix),
		.rgb_in({VGA_R_IN, VGA_G_IN, VGA_B_IN}),
		.rgb_out(wg_rgb_a3)
	);

	function automatic [7:0] scale_half(input logic [7:0] channel);
		logic [8:0] rounded;
		begin
			rounded    = {1'b0, channel} + 9'd1;
			scale_half = rounded[8:1];
		end
	endfunction

	function automatic [7:0] scale_14_16(input logic [7:0] channel);
		logic [10:0] scaled;
		begin
			// Exact round(channel * 14 / 16), reduced to
			// floor((channel * 7 + 4) / 8).
			scaled      = ({3'd0, channel} << 3) - {3'd0, channel} + 11'd4;
			scale_14_16 = scaled[10:3];
		end
	endfunction

	// Keep the WG6100 output adder separate from Flux Stage C2a comparators.
	(* preserve, dont_retime *)
	logic [7:0] cs_r;
	(* preserve, dont_retime *)
	logic [7:0] cs_g;
	(* preserve, dont_retime *)
	logic [7:0] cs_b;
	logic       cs_hs;
	logic       cs_vs;
	logic       cs_hblank;
	logic       cs_vblank;

	// Stage C1: blanking clamp and native/WG6100 selection.
	always_ff @(posedge clk_sys) begin
		if (reset) begin
			cs_r      <= 8'd0;
			cs_g      <= 8'd0;
			cs_b      <= 8'd0;
			cs_hs     <= 1'b1;
			cs_vs     <= 1'b1;
			cs_hblank <= 1'b1;
			cs_vblank <= 1'b1;
		end else if (ce_pix) begin
			cs_hs     <= native_a3.hs;
			cs_vs     <= native_a3.vs;
			cs_hblank <= native_a3.hblank;
			cs_vblank <= native_a3.vblank;
			if (native_a3.hblank || native_a3.vblank) begin
				cs_r <= 8'd0;
				cs_g <= 8'd0;
				cs_b <= 8'd0;
			end else begin
				cs_r <= color_space_wg6100_709_q ? wg_rgb_a3[23:16] : native_a3.r;
				cs_g <= color_space_wg6100_709_q ? wg_rgb_a3[15:8] : native_a3.g;
				cs_b <= color_space_wg6100_709_q ? wg_rgb_a3[7:0] : native_a3.b;
			end
		end
	end

	// C2a-C2h align the standard color, Flux selection and video timing.
	typedef struct packed {
		logic [23:0] std_rgb;
		logic        is_cycle;
		logic [3:0]  sync;
	} c2_side_t;
	c2_side_t c2_side [0:7];

	wire [23:0] flux_rgb_h;
	vfb_flux flux (
		.clk_sys(clk_sys), .reset(reset), .ce_pix(ce_pix),
		.cs_r(cs_r), .cs_g(cs_g), .cs_b(cs_b), .cs_vblank(cs_vblank),
		.enable(presentation_color_q == CHANNEL_FLUX), .output_120hz_q(output_120hz_q),
		.flux_rgb_h(flux_rgb_h)
	);

	// Keep the C2i color-mode mux separate from the C3 slot-mask predicates.
	(* preserve, dont_retime *)
	logic [7:0] ch_r;
	(* preserve, dont_retime *)
	logic [7:0] ch_g;
	(* preserve, dont_retime *)
	logic [7:0] ch_b;
	logic       ch_hs;
	logic       ch_vs;
	logic       ch_hblank;
	logic       ch_vblank;

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			for (int k = 0; k < 8; k = k + 1)
				c2_side[k] <= {24'd0, 1'b0, 4'b1111};
			ch_r      <= 8'd0;
			ch_g      <= 8'd0;
			ch_b      <= 8'd0;
			ch_hs     <= 1'b1;
			ch_vs     <= 1'b1;
			ch_hblank <= 1'b1;
			ch_vblank <= 1'b1;
		end else if (ce_pix) begin
			logic [9:0]  grey_sum;
			logic [7:0]  grey;
			logic [23:0] std_rgb_next;

			// C2a selects a channel permutation or (R + 2G + B) / 4 for grayscale.
			grey_sum = {2'd0, cs_r} + {1'd0, cs_g, 1'b0} + {2'd0, cs_b};
			grey     = grey_sum[9:2];
			case (presentation_color_q)
				CHANNEL_ORIGINAL: std_rgb_next = {cs_r, cs_g, cs_b};
				CHANNEL_RBG:      std_rgb_next = {cs_r, cs_b, cs_g};
				CHANNEL_GRB:      std_rgb_next = {cs_g, cs_r, cs_b};
				CHANNEL_GBR:      std_rgb_next = {cs_g, cs_b, cs_r};
				CHANNEL_BRG:      std_rgb_next = {cs_b, cs_r, cs_g};
				CHANNEL_BGR:      std_rgb_next = {cs_b, cs_g, cs_r};
				CHANNEL_BW:       std_rgb_next = {grey, grey, grey};
				default:          std_rgb_next = {cs_r, cs_g, cs_b};
			endcase

			c2_side[0].std_rgb  <= std_rgb_next;
			c2_side[0].is_cycle <= (presentation_color_q == CHANNEL_FLUX);
			c2_side[0].sync     <= {cs_hs, cs_vs, cs_hblank, cs_vblank};

			for (int k = 1; k < 8; k = k + 1)
				c2_side[k] <= c2_side[k-1];

			// C2i selects the aligned RGB result and registers it with sync and blanking.
			{ch_hs, ch_vs, ch_hblank, ch_vblank} <= c2_side[7].sync;
			{ch_r, ch_g, ch_b}                   <= c2_side[7].is_cycle ? flux_rgb_h
			                                                            : c2_side[7].std_rgb;
		end
	end

	// Approximate CRT mask texture by dimming alternate columns or rows.
	// Mild closes the gaps in highlights when any channel reaches 200.
	// C3 looks up round(channel * 0.67) in parallel with the other mask levels.
	// For Medium gaps, selected_medium makes C4 use the lookup result
	// in place of selected_r, selected_g and selected_b.
	logic [7:0] medium_rgb [0:2];
	(* preserve, dont_retime *) logic selected_medium;
	genvar c;
	generate for (c = 0; c < 3; c = c + 1) begin : medium_channel
		(* romstyle = "M10K" *) logic [7:0] mask_rom [0:255];
		wire [7:0] channel_in = c == 0 ? ch_r : c == 1 ? ch_g : ch_b;
		initial begin
			for (int i = 0; i < 256; i = i + 1)
				mask_rom[i] = 8'((i * 67 + 50) / 100);
		end
		always_ff @(posedge clk_sys) if (ce_pix) medium_rgb[c] <= mask_rom[channel_in];
	end endgenerate

	logic [7:0] selected_r;
	logic [7:0] selected_g;
	logic [7:0] selected_b;
	logic       selected_hs;
	logic       selected_vs;
	logic       selected_hblank;
	logic       selected_vblank;

	logic slot_column_parity;
	logic slot_row_parity;
	logic slot_line_active;

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			selected_r         <= 8'd0;
			selected_g         <= 8'd0;
			selected_b         <= 8'd0;
			selected_hs        <= 1'b1;
			selected_vs        <= 1'b1;
			selected_hblank    <= 1'b1;
			selected_vblank    <= 1'b1;
			selected_medium    <= 1'b0;
			slot_column_parity <= 1'b0;
			slot_row_parity    <= 1'b0;
			slot_line_active   <= 1'b0;
		end else if (ce_pix) begin
			logic gap_position;
			logic close_gap;

			selected_hs     <= ch_hs;
			selected_vs     <= ch_vs;
			selected_hblank <= ch_hblank;
			selected_vblank <= ch_vblank;

			gap_position = (slot_mask_mode_q != SLOT_MASK_OFF) &&
			               (slot_mask_rows_q ? slot_row_parity : slot_column_parity);
			close_gap    = (slot_mask_mode_q == SLOT_MASK_MILD) &&
			               ((ch_r >= 8'd200) || (ch_g >= 8'd200) || (ch_b >= 8'd200));
			selected_medium <= !ch_hblank && !ch_vblank && gap_position &&
			                   slot_mask_mode_q == SLOT_MASK_MEDIUM;

			if (ch_hblank || ch_vblank) begin
				selected_r         <= 8'd0;
				selected_g         <= 8'd0;
				selected_b         <= 8'd0;
				slot_column_parity <= 1'b0;
				if (ch_vblank) begin
					slot_row_parity  <= 1'b0;
					slot_line_active <= 1'b0;
				end else begin
					if (slot_line_active) slot_row_parity <= ~slot_row_parity;
					slot_line_active <= 1'b0;
				end
			end else begin
				if (gap_position && !close_gap) begin
					case (slot_mask_mode_q)
						SLOT_MASK_MAX: begin
							selected_r <= scale_half(ch_r);
							selected_g <= scale_half(ch_g);
							selected_b <= scale_half(ch_b);
						end
						default:       begin
							selected_r <= scale_14_16(ch_r);
							selected_g <= scale_14_16(ch_g);
							selected_b <= scale_14_16(ch_b);
						end
					endcase
				end else begin
					selected_r <= ch_r;
					selected_g <= ch_g;
					selected_b <= ch_b;
				end
				slot_column_parity <= ~slot_column_parity;
				slot_line_active   <= 1'b1;
			end
		end
	end

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			VGA_R_OUT      <= 8'd0;
			VGA_G_OUT      <= 8'd0;
			VGA_B_OUT      <= 8'd0;
			VGA_HS_OUT     <= 1'b1;
			VGA_VS_OUT     <= 1'b1;
			VGA_HBLANK_OUT <= 1'b1;
			VGA_VBLANK_OUT <= 1'b1;
		end else if (ce_pix) begin
			VGA_R_OUT      <= selected_medium ? medium_rgb[0] : selected_r;
			VGA_G_OUT      <= selected_medium ? medium_rgb[1] : selected_g;
			VGA_B_OUT      <= selected_medium ? medium_rgb[2] : selected_b;
			VGA_HS_OUT     <= selected_hs;
			VGA_VS_OUT     <= selected_vs;
			VGA_HBLANK_OUT <= selected_hblank;
			VGA_VBLANK_OUT <= selected_vblank;
		end
	end
endmodule

`default_nettype wire
