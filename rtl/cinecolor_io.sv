// ============================================================================
// CineColor ROM/DIP loader wrapper, Boxing Bugs spinner, and cabinet I/O map.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
// ============================================================================

`default_nettype none

module cinecolor_io (
	input  wire         clk, reset, machine_reset, pause,
	input  wire         download, wr,
	input  wire  [15:0] index,
	input  wire  [26:0] addr,
	input  wire   [7:0] data,
	input  wire  [31:0] joy0,       joy1,
	input  wire  [15:0] analog_l_0, analog_r_0,
	input  wire  [15:0] analog_l_1, analog_r_1,
	input  wire   [8:0] spinner_0,  spinner_1,
	input  wire   [7:0] paddle_0,   paddle_1,
	input  wire  [24:0] ps2_mouse,
	input  wire   [1:0] stick_mode,
	input  wire   [3:0] dial_sensitivity,
	input  wire         dial_reverse,
	input  wire   [7:0] dial_offset,
	input  wire         mux_select,
	input  wire         spinner_read,
	output logic        boxing, loaded, rom_wr,
	output logic [15:0] inputs,
	output logic  [7:0] switches
);
	wire [7:0] dips;
	cinecolor_loader loader (
		.clk     (clk),
		.reset   (reset),
		.download(download),
		.wr      (wr),
		.index   (index),
		.addr    (addr),
		.data    (data),
		.boxing  (boxing),
		.loaded  (loaded),
		.rom_wr  (rom_wr),
		.dips    (dips)
	);

	wire  [31:0] joy = joy0 | joy1;
	logic  [7:0] dial;
	cinecolor_spinner boxing_dial (
		.clk              (clk),
		.reset            (machine_reset || !boxing),
		.pause            (pause),
		.spinner_0        (spinner_0),
		.spinner_1        (spinner_1),
		.paddle_0         (paddle_0),
		.paddle_1         (paddle_1),
		.ps2_mouse        (ps2_mouse),
		.analog_l_0       (analog_l_0),
		.analog_r_0       (analog_r_0),
		.analog_l_1       (analog_l_1),
		.analog_r_1       (analog_r_1),
		.dpad_left        (joy[1]),
		.dpad_right       (joy[0]),
		.stick_mode       (stick_mode),
		.sensitivity      (dial_sensitivity),
		.direction_reverse(dial_reverse),
		.dial_offset      (dial_offset),
		.dial             (dial)
	);

	// OUT1 inhibits U16/U17 via U6 (schematic 72-11516-00, A-25/A-26), a hold MAME
	// does not model. Keep one count across eight reads while host motion accumulates.
	logic [7:0] dial_read;
	always_ff @(posedge clk) begin
		if (machine_reset || !boxing) dial_read <= 8'd0;
		else if (!spinner_read)       dial_read <= dial;
	end

	// The WotW MRA groups Shield Time (E2 SW1 and SW3) in dips[2:1].
	// Swap dips[1:0] to restore physical switch order.
	wire [6:0] physical_dips = boxing ? dips[6:0] : {dips[6:2], dips[0], dips[1]};
	always_comb begin
		// E4 switch multiplexer on the CCPU board.
		switches = {!joy[8], physical_dips[6], physical_dips[1], physical_dips[0],
		            physical_dips[3], physical_dips[4], physical_dips[5], physical_dips[2]};
		inputs   = 16'hffff;
		if (boxing) begin
			// OUT7 selects the high nibble first, then the low nibble.
			inputs[15:12] = mux_select ? dial_read[3:0] : dial_read[7:4];
			// Following schematic A-9, P0..P5 wire cannon, glove and start/panic on both sides.
			// The board has a separate active-low bookkeeping switch on P6, which MAME ignores.
			inputs[6]   = dips[7];
			inputs[5:3] = ~{joy0[4] || ps2_mouse[0], joy0[5] || ps2_mouse[1], joy[6]};
			inputs[2:0] = ~{joy[7], joy1[5], joy1[4]};
		end else begin
			// War of the Worlds active-low inputs: Start 1/2, Left/Right, Shield, Fire.
			inputs[0]  = !joy[6];
			inputs[2]  = !joy[7];
			inputs[6]  = !joy[1];
			inputs[8]  = !joy[0];
			inputs[10] = !joy[5];
			inputs[12] = !joy[4];
		end
	end
endmodule

`default_nettype wire
