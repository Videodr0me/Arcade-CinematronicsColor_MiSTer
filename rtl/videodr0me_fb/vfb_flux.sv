// ============================================================================
// Flux 7-color tetrahedral gamma-2.2 linear-light color cycler.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Rotates R -> Y -> G -> C -> B -> M -> W -> R over 160 frames/step at 60 Hz
// or 320 frames/step at 120 Hz. Pipeline latency: 8 pixel enables (C2a-C2h).
// ============================================================================

`default_nettype none

module vfb_flux (
	input  wire        clk_sys,   reset,  ce_pix,
	input  wire [7:0]  cs_r,      cs_g,   cs_b,
	input  wire        cs_vblank, enable, output_120hz_q,
	output wire [23:0] flux_rgb_h
);
	import vfb_curve_pkg::*;
	// 7-color expanded spectral ring: R -> Y -> G -> C -> B -> M -> W -> R.
	// ring_mask[p] holds the {R, G, B} enable mask for (p + step) mod 7.
	localparam logic [2:0] RING_INIT [0:6] = '{
		3'b100,  // 0: R
		3'b110,  // 1: Y
		3'b010,  // 2: G
		3'b011,  // 3: C
		3'b001,  // 4: B
		3'b101,  // 5: M
		3'b111   // 6: W
	};

	// Frame-phase counter for Flux: 160 frames/step at 60 Hz, 320 at 120 Hz.
	// Advances once per frame on cs_vblank rising edge so every frame is tear-free.
	// Uses an exact mod-5 accumulator for w1 = floor(frame * 256 / N).
	logic       cs_vblank_q;
	logic       cycle_120hz_q;
	logic [2:0] ring_mask [0:6];
	logic [8:0] cycle_frame;
	logic [7:0] cycle_w1;
	logic [2:0] cycle_rem;

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			cs_vblank_q   <= 1'b1;
			cycle_120hz_q <= 1'b0;
			for (int p = 0; p < 7; p = p + 1)
				ring_mask[p] <= RING_INIT[p];
			cycle_frame <= 9'd0;
			cycle_w1    <= 8'd0;
			cycle_rem   <= 3'd0;
		end else if (ce_pix) begin
			cs_vblank_q   <= cs_vblank;
			cycle_120hz_q <= output_120hz_q;
			// Disabling Flux or changing the output rate resets the color sequence
			// to its first step on the next pixel enable.
			if (!enable || (output_120hz_q != cycle_120hz_q)) begin
				for (int p = 0; p < 7; p = p + 1)
					ring_mask[p] <= RING_INIT[p];
				cycle_frame <= 9'd0;
				cycle_w1    <= 8'd0;
				cycle_rem   <= 3'd0;
			end else if (cs_vblank && !cs_vblank_q) begin
				if (cycle_frame >= (output_120hz_q ? 9'd319 : 9'd159)) begin
					cycle_frame <= 9'd0;
					cycle_w1    <= 8'd0;
					cycle_rem   <= 3'd0;
					for (int p = 0; p < 7; p = p + 1)
						ring_mask[p] <= ring_mask[(p == 6) ? 0 : (p + 1)];
				end else begin
					cycle_frame <= cycle_frame + 9'd1;
					if (output_120hz_q) begin
						// +4/5 per frame over 320 frames
						if (cycle_rem == 3'd0) begin
							cycle_rem <= 3'd4;
						end else begin
							cycle_w1  <= cycle_w1 + 8'd1;
							cycle_rem <= cycle_rem - 3'd1;
						end
					end else begin
						// +8/5 per frame over 160 frames
						if (cycle_rem >= 3'd2) begin
							cycle_w1  <= cycle_w1 + 8'd2;
							cycle_rem <= cycle_rem - 3'd2;
						end else begin
							cycle_w1  <= cycle_w1 + 8'd1;
							cycle_rem <= cycle_rem + 3'd3;
						end
					end
				end
			end
		end
	end

	// Flux cycles seven colors in linear light over stages C2a-C2h.
	// Keep the first endpoint when both codes match or the blend weight is zero.
	typedef struct packed {
		logic [23:0] ca_rgb;
		logic [2:0]  eq_mask;
		logic [7:0]  w1;
	} flux_side_t;
	flux_side_t flux_side [0:7];

	// C2a registers the tetrahedral weights and selected ring masks.
	// C2b constructs the linearization ROM addresses from the three weighted channel terms.
	logic  [7:0] c2a_wp,   c2a_ws,   c2a_ww;
	logic  [2:0] c2a_mp_a, c2a_ms_a, c2a_mw_a;
	logic  [2:0] c2a_mp_b, c2a_ms_b, c2a_mw_b;
	logic [23:0] c2b_cb_q;

	wire   [7:0] c2b_ca [0:2];
	wire   [7:0] c2b_cb [0:2];
	assign       c2b_ca[0] = (c2a_mp_a[2] ? c2a_wp : 8'd0) + (c2a_ms_a[2] ? c2a_ws : 8'd0) +
	                         (c2a_mw_a[2] ? c2a_ww : 8'd0);
	assign       c2b_ca[1] = (c2a_mp_a[1] ? c2a_wp : 8'd0) + (c2a_ms_a[1] ? c2a_ws : 8'd0) +
	                         (c2a_mw_a[1] ? c2a_ww : 8'd0);
	assign       c2b_ca[2] = (c2a_mp_a[0] ? c2a_wp : 8'd0) + (c2a_ms_a[0] ? c2a_ws : 8'd0) +
	                         (c2a_mw_a[0] ? c2a_ww : 8'd0);
	assign       c2b_cb[0] = (c2a_mp_b[2] ? c2a_wp : 8'd0) + (c2a_ms_b[2] ? c2a_ws : 8'd0) +
	                         (c2a_mw_b[2] ? c2a_ww : 8'd0);
	assign       c2b_cb[1] = (c2a_mp_b[1] ? c2a_wp : 8'd0) + (c2a_ms_b[1] ? c2a_ws : 8'd0) +
	                         (c2a_mw_b[1] ? c2a_ww : 8'd0);
	assign       c2b_cb[2] = (c2a_mp_b[0] ? c2a_wp : 8'd0) + (c2a_ms_b[0] ? c2a_ws : 8'd0) +
	                         (c2a_mw_b[0] ? c2a_ww : 8'd0);

	wire         [14:0] lin_a_m [0:2];
	wire         [14:0] lin_b_m [0:2];
	logic        [14:0] lin_a_c [0:2];
	logic        [14:0] lin_b_c [0:2];
	logic        [14:0] lin_a_d [0:2];
	logic signed [15:0] diff_d [0:2];
	logic        [14:0] lin_a_e [0:2];
	logic signed [23:0] prod_e [0:2];
	logic        [9:0]  enc_addr_f [0:2];
	wire         [7:0]  enc_m [0:2];
	logic        [7:0]  enc_h [0:2];

	genvar ch;
	generate for (ch = 0; ch < 3; ch = ch + 1) begin : cycle_lut
		vfb_curve_rom_dp #(.ADDR_W(8), .DATA_W(15), .CURVE(FLUX_LINEAR)) lin_rom (
			.clk(clk_sys),
			.ce(ce_pix),
			.addr_a(c2b_ca[ch]),
			.addr_b(c2b_cb[ch]),
			.q_a(lin_a_m[ch]),
			.q_b(lin_b_m[ch])
		);
		vfb_curve_rom_sp #(.ADDR_W(10), .DATA_W(8), .CURVE(FLUX_ENCODE)) enc_rom (
			.clk(clk_sys),
			.ce(ce_pix),
			.addr(enc_addr_f[ch]),
			.q(enc_m[ch])
		);
	end endgenerate

	always_ff @(posedge clk_sys) begin
		if (reset) begin
			for (int k = 0; k < 8; k = k + 1)
				flux_side[k] <= {24'd0, 3'b111, 8'd0};
			c2a_wp   <=  8'd0;
			c2a_ws   <=  8'd0;
			c2a_ww   <=  8'd0;
			c2a_mp_a <=  3'd0;
			c2a_ms_a <=  3'd0;
			c2a_mw_a <=  3'd0;
			c2a_mp_b <=  3'd0;
			c2a_ms_b <=  3'd0;
			c2a_mw_b <=  3'd0;
			c2b_cb_q <= 24'd0;
			for (int k = 0; k < 3; k = k + 1) begin
				lin_a_c[k]    <=  15'd0;
				lin_b_c[k]    <=  15'd0;
				lin_a_d[k]    <=  15'd0;
				diff_d[k]     <= 16'sd0;
				lin_a_e[k]    <=  15'd0;
				prod_e[k]     <= 24'sd0;
				enc_addr_f[k] <=  10'd0;
				enc_h[k]      <=   8'd0;
			end
		end else if (ce_pix) begin
			logic [8:0] diff_rg, diff_rb, diff_gb;
			logic       rg,      rb,      gb;
			logic [7:0] d_rg, d_gr, d_rb, d_br, d_gb, d_bg;

			diff_rg = {1'b0, cs_r} - {1'b0, cs_g};
			diff_rb = {1'b0, cs_r} - {1'b0, cs_b};
			diff_gb = {1'b0, cs_g} - {1'b0, cs_b};
			rg      = !diff_rg[8];
			rb      = !diff_rb[8];
			gb      = !diff_gb[8];
			d_rg    = diff_rg[7:0];
			d_gr    = cs_g - cs_r;
			d_rb    = diff_rb[7:0];
			d_br    = cs_b - cs_r;
			d_gb    = diff_gb[7:0];
			d_bg    = cs_b - cs_g;

			if (rg && rb) begin
				c2a_mp_a <= ring_mask[0];
				c2a_mp_b <= ring_mask[1];
				if (gb) begin
					c2a_ms_a <= ring_mask[1];
					c2a_ms_b <= ring_mask[2];
					c2a_wp   <= d_rg;
					c2a_ws   <= d_gb;
					c2a_ww   <= cs_b;
				end else begin
					c2a_ms_a <= ring_mask[5];
					c2a_ms_b <= ring_mask[6];
					c2a_wp   <= d_rb;
					c2a_ws   <= d_bg;
					c2a_ww   <= cs_g;
				end
			end else if (!rg && gb) begin
				c2a_mp_a <= ring_mask[2];
				c2a_mp_b <= ring_mask[3];
				if (rb) begin
					c2a_ms_a <= ring_mask[1];
					c2a_ms_b <= ring_mask[2];
					c2a_wp   <= d_gr;
					c2a_ws   <= d_rb;
					c2a_ww   <= cs_b;
				end else begin
					c2a_ms_a <= ring_mask[3];
					c2a_ms_b <= ring_mask[4];
					c2a_wp   <= d_gb;
					c2a_ws   <= d_br;
					c2a_ww   <= cs_r;
				end
			end else begin
				c2a_mp_a <= ring_mask[4];
				c2a_mp_b <= ring_mask[5];
				if (rg) begin
					c2a_ms_a <= ring_mask[5];
					c2a_ms_b <= ring_mask[6];
					c2a_wp   <= d_br;
					c2a_ws   <= d_rg;
					c2a_ww   <= cs_g;
				end else begin
					c2a_ms_a <= ring_mask[3];
					c2a_ms_b <= ring_mask[4];
					c2a_wp   <= d_bg;
					c2a_ws   <= d_gr;
					c2a_ww   <= cs_r;
				end
			end
			c2a_mw_a <= ring_mask[6];
			c2a_mw_b <= ring_mask[0];

			flux_side[0].ca_rgb  <=  24'd0;
			flux_side[0].eq_mask <= 3'b111;
			flux_side[0].w1      <= cycle_w1;

			// C2b: lin_rom latches c2b_ca/c2b_cb; capture ca_rgb and c2b_cb_q in parallel.
			flux_side[1]        <= flux_side[0];
			flux_side[1].ca_rgb <= {c2b_ca[0], c2b_ca[1], c2b_ca[2]};
			c2b_cb_q            <= {c2b_cb[0], c2b_cb[1], c2b_cb[2]};

			// C2c marks each channel that can keep its first-endpoint code (ca_rgb) at C2h.
			// A zero weight selects all three. Otherwise only matching channels bypass the blend.
			flux_side[2]         <= flux_side[1];
			flux_side[2].eq_mask <= {3{flux_side[1].w1 == 8'd0}} |
			                        {flux_side[1].ca_rgb[23:16] == c2b_cb_q[23:16],
			                         flux_side[1].ca_rgb[15:8]  == c2b_cb_q[15:8],
			                         flux_side[1].ca_rgb[7:0]   == c2b_cb_q[7:0]};

			for (int k = 3; k < 8; k = k + 1)
				flux_side[k] <= flux_side[k-1];

			// C2c..C2h: M10K capture, signed diff, DSP multiply, blend/addr, LUT read, capture.
			for (int k = 0; k < 3; k = k + 1) begin
				logic signed [23:0] prod_round;
				logic signed [16:0] l_blend;
				logic        [14:0] l_u;

				// C2c: register both linear-light ROM outputs before subtraction.
				lin_a_c[k] <= lin_a_m[k];
				lin_b_c[k] <= lin_b_m[k];

				// C2d: signed light delta.
				lin_a_d[k] <= lin_a_c[k];
				diff_d[k]  <= $signed({1'b0, lin_b_c[k]}) - $signed({1'b0, lin_a_c[k]});

				// C2e uses a registered 9x16 DSP multiply with the C2d weight in flux_side[3].
				lin_a_e[k] <= lin_a_d[k];
				prod_e[k]  <= $signed({1'b0, flux_side[3].w1}) * diff_d[k];

				// C2f: blend L = linA + ((w1 * (linB - linA) + 128) >>> 8)
				// and build the 3-zone encode LUT address.
				prod_round = prod_e[k] + 24'sd128;
				l_blend    = $signed({2'b00, lin_a_e[k]}) +
				             $signed({prod_round[23], prod_round[23:8]});
				l_u        = l_blend[14:0];
				if (l_u[14])          enc_addr_f[k] <= 10'd1023;
				else if (|l_u[13:11]) enc_addr_f[k] <= {1'b1,  l_u[13:5]};
				else if (|l_u[10:8])  enc_addr_f[k] <= {2'b01, l_u[10:3]};
				else                  enc_addr_f[k] <= {2'b00, l_u[7:0]};

				// C2h: register SP-M10K re-encoded output locally (C2g was ROM read).
				enc_h[k] <= enc_m[k];
			end
		end
	end

	assign flux_rgb_h[23:16] = flux_side[7].eq_mask[2] ? flux_side[7].ca_rgb[23:16] : enc_h[0];
	assign flux_rgb_h[15:8]  = flux_side[7].eq_mask[1] ? flux_side[7].ca_rgb[15:8] : enc_h[1];
	assign flux_rgb_h[7:0]   = flux_side[7].eq_mask[0] ? flux_side[7].ca_rgb[7:0] : enc_h[2];
endmodule

`default_nettype wire
