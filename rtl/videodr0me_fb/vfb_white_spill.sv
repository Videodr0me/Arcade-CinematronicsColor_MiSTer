// ============================================================================
// Post-optics equal-brightness (Rec. 709, gamma 2.2 display-light) white spill.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Converts RGB101010 optical pixels to RGB888 before final CRT
// presentation. Whenever max(R,G,B) >= 256 and at least one channel is below
// 255, solves for the equal per-channel code increment s in 0..255 whose added
// Rec. 709 display light (gamma 2.2) matches (127 / 255) * (peak - 255) / 2048.
//
// The 127/255 gain and the divisor of 2048 set how quickly highlights approach white.
// Pipeline latency: 29 pixel enables (sync and blanking travel in lockstep).
// ============================================================================

`default_nettype none

module vfb_white_spill (
	input  wire        clk_sys,
	input  wire        reset,
	input  wire        ce_pix,

	input  wire  [9:0] VGA_R_IN,
	input  wire  [9:0] VGA_G_IN,
	input  wire  [9:0] VGA_B_IN,
	input  wire        VGA_HS_IN,
	input  wire        VGA_VS_IN,
	input  wire        VGA_HBLANK_IN,
	input  wire        VGA_VBLANK_IN,

	output logic [7:0] VGA_R_OUT,
	output logic [7:0] VGA_G_OUT,
	output logic [7:0] VGA_B_OUT,
	output logic       VGA_HS_OUT,
	output logic       VGA_VS_OUT,
	output logic       VGA_HBLANK_OUT,
	output logic       VGA_VBLANK_OUT
);
	// Per-channel Q16 display-light tables: round(65536 * w_c * (v / 255)^2.2).
	// White sum: LR[255] + LG[255] + LB[255] = 13933 + 46871 + 4732 = 65536.
	import vfb_curve_pkg::*;

	function automatic logic [7:0] sat_add8(input logic [7:0] a, input logic [7:0] b);
		logic [8:0] sum;
		begin
			sum      = {1'b0, a} + {1'b0, b};
			sat_add8 = sum[8] ? 8'd255 : sum[7:0];
		end
	endfunction

	function automatic logic [7:0] sat_add8_inc(input logic [7:0] a, input logic [7:0] b);
		logic [8:0] sum;
		begin
			sum          = {1'b0, a} + {1'b0, b} + 9'd1;
			sat_add8_inc = sum[8] ? 8'd255 : sum[7:0];
		end
	endfunction

	// Stage 0: peak and saturated base channels feed slot-0 ROMs directly.
	wire [9:0] peak_rg  = (VGA_R_IN >= VGA_G_IN) ? VGA_R_IN : VGA_G_IN;
	wire [9:0] peak_in  = (peak_rg >= VGA_B_IN) ? peak_rg : VGA_B_IN;
	wire [7:0] br_in    = (|VGA_R_IN[9:8]) ? 8'd255 : VGA_R_IN[7:0];
	wire [7:0] bg_in    = (|VGA_G_IN[9:8]) ? 8'd255 : VGA_G_IN[7:0];
	wire [7:0] bb_in    = (|VGA_B_IN[9:8]) ? 8'd255 : VGA_B_IN[7:0];
	wire       blank_in = VGA_HBLANK_IN || VGA_VBLANK_IN;

	logic [7:0] s0_br, s0_bg, s0_bb;
	logic [9:0] s0_peak;
	logic       s0_blank;
	logic [3:0] s0_sync;

	logic [7:0] s1_br, s1_bg, s1_bb;
	logic       s1_colored, s1_blank;
	logic [9:0] s1_excess;
	logic [5:0] s1_lt_sub;
	logic [3:0] s1_sync;

	// Nine parallel lookup slots (slot 0 = base luminance, slots 1..8 = binary-search bits 7..0).
	logic [7:0]  lut_addr_r [0:8];
	logic [7:0]  lut_addr_g [0:8];
	logic [7:0]  lut_addr_b [0:8];
	wire  [13:0] lut_qr     [0:8];
	wire  [15:0] lut_qg     [0:8];
	wire  [12:0] lut_qb     [0:8];
	logic [13:0] lut_qr_q   [0:8];
	logic [15:0] lut_qg_q   [0:8];
	logic [12:0] lut_qb_q   [0:8];

	// Capture every M10K ROM output into a local FF before arithmetic/compare.
	always_ff @(posedge clk_sys) begin
		if (ce_pix) begin
			for (int k = 0; k <= 8; k++) begin
				lut_qr_q[k] <= lut_qr[k];
				lut_qg_q[k] <= lut_qg[k];
				lut_qb_q[k] <= lut_qb[k];
			end
		end
	end

	// Per channel, four two-read wrappers serve slots 0..7 and a one-read wrapper serves slot 8.
	genvar p;
	generate for (p = 0; p < 4; p = p + 1) begin : lut_pair
		vfb_curve_rom_dp #(.ADDR_W(8), .DATA_W(14), .CURVE(SPILL_RED)) rom_r (
			.clk(clk_sys), .ce(ce_pix),
			.addr_a(lut_addr_r[2*p]), .addr_b(lut_addr_r[2*p+1]),
			.q_a(lut_qr[2*p]),        .q_b(lut_qr[2*p+1])
		);
		vfb_curve_rom_dp #(.ADDR_W(8), .DATA_W(16), .CURVE(SPILL_GREEN)) rom_g (
			.clk(clk_sys), .ce(ce_pix),
			.addr_a(lut_addr_g[2*p]), .addr_b(lut_addr_g[2*p+1]),
			.q_a(lut_qg[2*p]),        .q_b(lut_qg[2*p+1])
		);
		vfb_curve_rom_dp #(.ADDR_W(8), .DATA_W(13), .CURVE(SPILL_BLUE)) rom_b (
			.clk(clk_sys), .ce(ce_pix),
			.addr_a(lut_addr_b[2*p]), .addr_b(lut_addr_b[2*p+1]),
			.q_a(lut_qb[2*p]),        .q_b(lut_qb[2*p+1])
		);
	end endgenerate

	vfb_curve_rom_sp #(.ADDR_W(8), .DATA_W(14), .CURVE(SPILL_RED)) rom_r_last (
		.clk(clk_sys), .ce(ce_pix), .addr(lut_addr_r[8]), .q(lut_qr[8])
	);
	vfb_curve_rom_sp #(.ADDR_W(8), .DATA_W(16), .CURVE(SPILL_GREEN)) rom_g_last (
		.clk(clk_sys), .ce(ce_pix), .addr(lut_addr_g[8]), .q(lut_qg[8])
	);
	vfb_curve_rom_sp #(.ADDR_W(8), .DATA_W(13), .CURVE(SPILL_BLUE)) rom_b_last (
		.clk(clk_sys), .ce(ce_pix), .addr(lut_addr_b[8]), .q(lut_qb[8])
	);

	// Unrolled 8-step binary search state (bs_*[0..8]; steps j = 0..7 test bit 7-j).
	logic [7:0]  bs_br      [0:8];
	logic [7:0]  bs_bg      [0:8];
	logic [7:0]  bs_bb      [0:8];
	logic [7:0]  bs_s       [0:8];
	logic [16:0] bs_L_lo    [0:8];
	logic [16:0] bs_L_hi    [0:8];
	logic [16:0] bs_L_goal  [0:8];
	logic        bs_colored [0:8];
	logic        bs_blank   [0:8];
	logic [3:0]  bs_sync    [0:8];

	logic [7:0]  mid1_br      [0:7];
	logic [7:0]  mid1_bg      [0:7];
	logic [7:0]  mid1_bb      [0:7];
	logic [7:0]  mid1_s       [0:7];
	logic [7:0]  mid1_cand    [0:7];
	logic [16:0] mid1_L_lo    [0:7];
	logic [16:0] mid1_L_hi    [0:7];
	logic [16:0] mid1_L_goal  [0:7];
	logic        mid1_colored [0:7];
	logic        mid1_blank   [0:7];
	logic [3:0]  mid1_sync    [0:7];

	logic [7:0]  mid2_br      [0:7];
	logic [7:0]  mid2_bg      [0:7];
	logic [7:0]  mid2_bb      [0:7];
	logic [7:0]  mid2_s       [0:7];
	logic [7:0]  mid2_cand    [0:7];
	logic [16:0] mid2_L_lo    [0:7];
	logic [16:0] mid2_L_hi    [0:7];
	logic [16:0] mid2_L_goal  [0:7];
	logic        mid2_colored [0:7];
	logic        mid2_blank   [0:7];
	logic [3:0]  mid2_sync    [0:7];
	logic [16:0] l_cand_q     [0:7];

	// Precomputed ROM addresses: slot 1 is computed in Stage 1 (pre_addr_*_0);
	// slots 2..8 (lo/hi) are computed in parallel with l_cand_q (Cycle B1) and
	// 2:1-muxed on the combinational compare take_step (Cycle B2).
	logic [7:0]  pre_addr_r_0,        pre_addr_g_0,        pre_addr_b_0;
	logic [7:0]  pre_addr_r_lo [0:6], pre_addr_g_lo [0:6], pre_addr_b_lo [0:6];
	logic [7:0]  pre_addr_r_hi [0:6], pre_addr_g_hi [0:6], pre_addr_b_hi [0:6];

	logic [17:0] cmp_diff_step [0:7];
	logic        take_step     [0:7];

	always_comb begin
		lut_addr_r[0] = br_in;
		lut_addr_g[0] = bg_in;
		lut_addr_b[0] = bb_in;
		lut_addr_r[1] = pre_addr_r_0;
		lut_addr_g[1] = pre_addr_g_0;
		lut_addr_b[1] = pre_addr_b_0;
		for (int j = 0; j < 8; j++) begin
			// Unsigned 18-bit subtraction uses a single dedicated carry chain;
			// MSB is 1 iff l_cand_q[j] < mid2_L_goal[j].
			cmp_diff_step[j] = {1'b0, l_cand_q[j]} - {1'b0, mid2_L_goal[j]};
			take_step[j]     = cmp_diff_step[j][17];
		end
		for (int j = 0; j < 7; j++) begin
			lut_addr_r[j+2] = take_step[j] ? pre_addr_r_hi[j] : pre_addr_r_lo[j];
			lut_addr_g[j+2] = take_step[j] ? pre_addr_g_hi[j] : pre_addr_g_lo[j];
			lut_addr_b[j+2] = take_step[j] ? pre_addr_b_hi[j] : pre_addr_b_lo[j];
		end
	end

	// Final tie-check registers split across Stages 27 and 28:
	// Stage 27 forms L_lo + L_hi and both candidate RGB outputs (s and s+1);
	// Stage 28 picks s when 2 * L_goal < L_lo + L_hi. A tie selects s+1.
	logic [17:0] tie_sum_q;
	logic [17:0] tie_goal2_q;
	logic [7:0]  tie_r0_q, tie_g0_q, tie_b0_q;
	logic [7:0]  tie_r1_q, tie_g1_q, tie_b1_q;
	logic [3:0]  tie_sync;

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			s0_br      <=    8'd0;
			s0_bg      <=    8'd0;
			s0_bb      <=    8'd0;
			s0_peak    <=   10'd0;
			s0_blank   <=    1'b1;
			s0_sync    <= 4'b1111;

			s1_br      <=    8'd0;
			s1_bg      <=    8'd0;
			s1_bb      <=    8'd0;
			s1_colored <=    1'b0;
			s1_blank   <=    1'b1;
			s1_excess  <=   10'd0;
			s1_lt_sub  <=    6'd0;
			s1_sync    <= 4'b1111;

			pre_addr_r_0 <= 8'd0;
			pre_addr_g_0 <= 8'd0;
			pre_addr_b_0 <= 8'd0;

			for (int j = 0; j <= 8; j++) begin
				bs_br[j]      <=      8'd0;
				bs_bg[j]      <=      8'd0;
				bs_bb[j]      <=      8'd0;
				bs_s[j]       <=      8'd0;
				bs_L_lo[j]    <=     17'd0;
				bs_L_hi[j]    <= 17'd65536;
				bs_L_goal[j]  <=     17'd0;
				bs_colored[j] <=      1'b0;
				bs_blank[j]   <=      1'b1;
				bs_sync[j]    <=   4'b1111;
			end
			for (int j = 0; j < 8; j++) begin
				mid1_br[j]      <=      8'd0;
				mid1_bg[j]      <=      8'd0;
				mid1_bb[j]      <=      8'd0;
				mid1_s[j]       <=      8'd0;
				mid1_cand[j]    <=      8'd0;
				mid1_L_lo[j]    <=     17'd0;
				mid1_L_hi[j]    <= 17'd65536;
				mid1_L_goal[j]  <=     17'd0;
				mid1_colored[j] <=      1'b0;
				mid1_blank[j]   <=      1'b1;
				mid1_sync[j]    <=   4'b1111;

				mid2_br[j]      <=      8'd0;
				mid2_bg[j]      <=      8'd0;
				mid2_bb[j]      <=      8'd0;
				mid2_s[j]       <=      8'd0;
				mid2_cand[j]    <=      8'd0;
				mid2_L_lo[j]    <=     17'd0;
				mid2_L_hi[j]    <= 17'd65536;
				mid2_L_goal[j]  <=     17'd0;
				mid2_colored[j] <=      1'b0;
				mid2_blank[j]   <=      1'b1;
				mid2_sync[j]    <=   4'b1111;
				l_cand_q[j]     <=     17'd0;
			end
			for (int j = 0; j < 7; j++) begin
				pre_addr_r_lo[j] <= 8'd0;
				pre_addr_g_lo[j] <= 8'd0;
				pre_addr_b_lo[j] <= 8'd0;
				pre_addr_r_hi[j] <= 8'd0;
				pre_addr_g_hi[j] <= 8'd0;
				pre_addr_b_hi[j] <= 8'd0;
			end

			tie_sum_q      <=   18'd0;
			tie_goal2_q    <=   18'd0;
			tie_r0_q       <=    8'd0;
			tie_g0_q       <=    8'd0;
			tie_b0_q       <=    8'd0;
			tie_r1_q       <=    8'd0;
			tie_g1_q       <=    8'd0;
			tie_b1_q       <=    8'd0;
			tie_sync       <= 4'b1111;

			VGA_R_OUT      <= 8'd0;
			VGA_G_OUT      <= 8'd0;
			VGA_B_OUT      <= 8'd0;
			VGA_HS_OUT     <= 1'b1;
			VGA_VS_OUT     <= 1'b1;
			VGA_HBLANK_OUT <= 1'b1;
			VGA_VBLANK_OUT <= 1'b1;
		end else if (ce_pix) begin
			logic [16:0] l_base;
			logic [15:0] l_target;
			logic  [9:0] e_plus8;
			logic  [9:0] sub_sum;
			logic        s0_all_sat;
			logic        tie_pick_lo;

			// Stage 0 (parallel with slot-0 ROM read)
			s0_br    <= br_in;
			s0_bg    <= bg_in;
			s0_bb    <= bb_in;
			s0_peak  <= peak_in;
			s0_blank <= blank_in;
			s0_sync  <= {VGA_HS_IN, VGA_VS_IN, VGA_HBLANK_IN, VGA_VBLANK_IN};

			// Stage 1 (parallel with slot-0 ROM capture).
			// For peak >= 256, e = peak - 255 in 1..768:
			// round(65536 * (127 / 255) * e / 2048) = 16 * e - floor((16 * e + 127) / 255)
			// = 16 * e - (((e + 8) + ((e + 8) >> 8)) >> 4), with e + 8 = peak - 247.
			s0_all_sat = (s0_br == 8'd255) && (s0_bg == 8'd255) && (s0_bb == 8'd255);
			e_plus8    = (|s0_peak[9:8]) ? (s0_peak - 10'd247) : 10'd0;
			sub_sum    = e_plus8 + {8'd0, e_plus8[9:8]};
			s1_br        <= s0_br;
			s1_bg        <= s0_bg;
			s1_bb        <= s0_bb;
			s1_colored   <= !s0_blank && (|s0_peak[9:8]) && !s0_all_sat;
			s1_blank     <= s0_blank;
			s1_excess    <= (|s0_peak[9:8]) ? (s0_peak - 10'd255) : 10'd0;
			s1_lt_sub    <= sub_sum[9:4];
			s1_sync      <= s0_sync;
			pre_addr_r_0 <= sat_add8(s0_br, 8'd128);
			pre_addr_g_0 <= sat_add8(s0_bg, 8'd128);
			pre_addr_b_0 <= sat_add8(s0_bb, 8'd128);

			// Stage 2: seed binary search (parallel with slot-1 ROM read)
			l_base   = {3'd0, lut_qr_q[0]} + {1'b0, lut_qg_q[0]} + {4'd0, lut_qb_q[0]};
			l_target = {2'd0, s1_excess, 4'd0} - {10'd0, s1_lt_sub};
			bs_br[0]      <= s1_br;
			bs_bg[0]      <= s1_bg;
			bs_bb[0]      <= s1_bb;
			bs_s[0]       <= 8'd0;
			bs_L_lo[0]    <= l_base;
			bs_L_hi[0]    <= 17'd65536;
			bs_L_goal[0]  <= l_base + {1'b0, l_target};
			bs_colored[0] <= s1_colored;
			bs_blank[0]   <= s1_blank;
			bs_sync[0]    <= s1_sync;

			// Stages 3..26: 8 binary-search iterations (3 cycles each):
			//   Cycle A:  capture M10K ROM outputs into lut_q*_q[j+1].
			//   Cycle B1: sum candidate display light into l_cand_q[j] and precompute
			//             next-step lo/hi ROM addresses in parallel.
			//   Cycle B2: carry-chain compare l_cand_q[j] < mid2_L_goal[j], update
			//             bs_*[j+1], and 2:1-mux next ROM address into M10K [j+2].
			for (int j = 0; j < 8; j++) begin
				mid1_br[j]      <= bs_br[j];
				mid1_bg[j]      <= bs_bg[j];
				mid1_bb[j]      <= bs_bb[j];
				mid1_s[j]       <= bs_s[j];
				mid1_cand[j]    <= bs_s[j] | (8'd1 << (7 - j));
				mid1_L_lo[j]    <= bs_L_lo[j];
				mid1_L_hi[j]    <= bs_L_hi[j];
				mid1_L_goal[j]  <= bs_L_goal[j];
				mid1_colored[j] <= bs_colored[j];
				mid1_blank[j]   <= bs_blank[j];
				mid1_sync[j]    <= bs_sync[j];

				mid2_br[j]      <= mid1_br[j];
				mid2_bg[j]      <= mid1_bg[j];
				mid2_bb[j]      <= mid1_bb[j];
				mid2_s[j]       <= mid1_s[j];
				mid2_cand[j]    <= mid1_cand[j];
				mid2_L_lo[j]    <= mid1_L_lo[j];
				mid2_L_hi[j]    <= mid1_L_hi[j];
				mid2_L_goal[j]  <= mid1_L_goal[j];
				mid2_colored[j] <= mid1_colored[j];
				mid2_blank[j]   <= mid1_blank[j];
				mid2_sync[j]    <= mid1_sync[j];
				l_cand_q[j]     <= {3'd0, lut_qr_q[j+1]} + {1'b0, lut_qg_q[j+1]} +
				                   {4'd0, lut_qb_q[j+1]};

				bs_br[j+1]      <= mid2_br[j];
				bs_bg[j+1]      <= mid2_bg[j];
				bs_bb[j+1]      <= mid2_bb[j];
				bs_s[j+1]       <= take_step[j] ? mid2_cand[j] : mid2_s[j];
				bs_L_lo[j+1]    <= take_step[j] ? l_cand_q[j] : mid2_L_lo[j];
				bs_L_hi[j+1]    <= take_step[j] ? mid2_L_hi[j] : l_cand_q[j];
				bs_L_goal[j+1]  <= mid2_L_goal[j];
				bs_colored[j+1] <= mid2_colored[j];
				bs_blank[j+1]   <= mid2_blank[j];
				bs_sync[j+1]    <= mid2_sync[j];
			end

			for (int j = 0; j < 7; j++) begin
				logic [7:0] cand_lo, cand_hi;
				cand_lo = mid1_s[j] | (8'd1 << (6 - j));
				cand_hi = mid1_s[j] | (8'd1 << (7 - j)) | (8'd1 << (6 - j));
				pre_addr_r_lo[j] <= sat_add8(mid1_br[j], cand_lo);
				pre_addr_g_lo[j] <= sat_add8(mid1_bg[j], cand_lo);
				pre_addr_b_lo[j] <= sat_add8(mid1_bb[j], cand_lo);
				pre_addr_r_hi[j] <= sat_add8(mid1_br[j], cand_hi);
				pre_addr_g_hi[j] <= sat_add8(mid1_bg[j], cand_hi);
				pre_addr_b_hi[j] <= sat_add8(mid1_bb[j], cand_hi);
			end

			// Stage 27: sum bracket bounds and prepare s and s+1 candidate RGB outputs.
			tie_sum_q   <= {1'b0, bs_L_lo[8]} + {1'b0, bs_L_hi[8]};
			tie_goal2_q <= {bs_L_goal[8], 1'b0};
			tie_r0_q    <= bs_blank[8] ? 8'd0
			                           : (!bs_colored[8] ? bs_br[8] : sat_add8(bs_br[8], bs_s[8]));
			tie_g0_q    <= bs_blank[8] ? 8'd0
			                           : (!bs_colored[8] ? bs_bg[8] : sat_add8(bs_bg[8], bs_s[8]));
			tie_b0_q    <= bs_blank[8] ? 8'd0
			                           : (!bs_colored[8] ? bs_bb[8] : sat_add8(bs_bb[8], bs_s[8]));
			tie_r1_q    <= bs_blank[8] ?
			               8'd0 :
			               (!bs_colored[8] ? bs_br[8] : sat_add8_inc(bs_br[8], bs_s[8]));
			tie_g1_q    <= bs_blank[8] ?
			               8'd0 :
			               (!bs_colored[8] ? bs_bg[8] : sat_add8_inc(bs_bg[8], bs_s[8]));
			tie_b1_q    <= bs_blank[8] ?
			               8'd0 :
			               (!bs_colored[8] ? bs_bb[8] : sat_add8_inc(bs_bb[8], bs_s[8]));
			tie_sync    <= bs_sync[8];

			// Stage 28: choose nearer display-light candidate and output aligned RGB888.
			tie_pick_lo = (tie_goal2_q < tie_sum_q);
			VGA_R_OUT      <= tie_pick_lo ? tie_r0_q : tie_r1_q;
			VGA_G_OUT      <= tie_pick_lo ? tie_g0_q : tie_g1_q;
			VGA_B_OUT      <= tie_pick_lo ? tie_b0_q : tie_b1_q;
			VGA_HS_OUT     <= tie_sync[3];
			VGA_VS_OUT     <= tie_sync[2];
			VGA_HBLANK_OUT <= tie_sync[1];
			VGA_VBLANK_OUT <= tie_sync[0];
		end
	end
endmodule

`default_nettype wire
