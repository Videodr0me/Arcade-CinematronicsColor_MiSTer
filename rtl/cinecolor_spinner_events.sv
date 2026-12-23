// ============================================================================
// Combine both spinners, both paddles and horizontal mouse motion in half-counts.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
// ============================================================================

`default_nettype none

module cinecolor_spinner_events (
	input  wire                clk, reset, armed, restart,
	input  wire         [8:0]  spinner_0, spinner_1,
	input  wire         [7:0]  paddle_0,  paddle_1,
	input  wire         [24:0] ps2_mouse,
	output logic signed [11:0] enc_half_q = 12'sd0
);
	logic [2:0] toggles   = 3'd0;
	logic [7:0] pad0_prev = 8'd0;
	logic [7:0] pad1_prev = 8'd0;
	logic [1:0] pad_seen  = 2'd0;

	wire signed [8:0] sp0_d = (spinner_0[8] != toggles[0]) ? $signed({spinner_0[7], spinner_0[7:0]})
	                                                       : 9'sd0;
	wire signed [8:0] sp1_d = (spinner_1[8] != toggles[1]) ? $signed({spinner_1[7], spinner_1[7:0]})
	                                                       : 9'sd0;
	wire signed [8:0] ms_d  = (ps2_mouse[24] != toggles[2]) ?
	                          $signed({ps2_mouse[4], ps2_mouse[15:8]}) :
	                          9'sd0;

	wire [7:0]        pad0_raw = paddle_0 - pad0_prev;
	wire [7:0]        pad1_raw = paddle_1 - pad1_prev;
	wire signed [8:0] pad0_s   = $signed({pad0_raw[7], pad0_raw});
	wire signed [8:0] pad1_s   = $signed({pad1_raw[7], pad1_raw});
	// While armed, ignore each paddle's first change. Then accept deltas from -64 to +64.
	wire signed [8:0] pad0_d = (pad_seen[0] && pad0_s >= -9'sd64 && pad0_s <= 9'sd64) ? pad0_s
	                                                                                  : 9'sd0;
	wire signed [8:0] pad1_d = (pad_seen[1] && pad1_s >= -9'sd64 && pad1_s <= 9'sd64) ? pad1_s
	                                                                                  : 9'sd0;

	// A spinner or paddle step contributes two half-counts. A mouse step contributes one.
	wire signed [11:0] enc_half = ({{2{sp0_d[8]}},  sp0_d,  1'b0}) +
	                              ({{2{sp1_d[8]}},  sp1_d,  1'b0}) +
	                              ({{2{pad0_d[8]}}, pad0_d, 1'b0}) +
	                              ({{2{pad1_d[8]}}, pad1_d, 1'b0}) +
	                              ({{3{ms_d[8]}},   ms_d});

	always_ff @(posedge clk) begin
		// Always track host toggles and paddles so paused motion never replays.
		toggles   <= {ps2_mouse[24], spinner_1[8], spinner_0[8]};
		pad0_prev <= paddle_0;
		pad1_prev <= paddle_1;
		if (reset) pad_seen <= 2'd0;
		else if (armed) begin
			if (paddle_0 != pad0_prev) pad_seen[0] <= 1'b1;
			if (paddle_1 != pad1_prev) pad_seen[1] <= 1'b1;
		end
		// Register the combined movement before applying sensitivity.
		enc_half_q <= restart ? 12'sd0 : enc_half;
	end
endmodule

`default_nettype wire
