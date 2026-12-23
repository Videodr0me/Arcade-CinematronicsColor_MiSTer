// ============================================================================
// CineColor MRA loader
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// MRA index 1 selects the game, index 254 writes DIP settings and index 0 loads ROM.
// On transfer completion, loaded = 1 requires a valid game and a sequential ROM
// download of exact length.
// ============================================================================

`default_nettype none

module cinecolor_loader (
	input  wire         clk, reset, download, wr,
	input  wire  [15:0] index,
	input  wire  [26:0] addr,
	input  wire  [7:0]  data,
	output logic        boxing, loaded, rom_wr,
	output wire  [7:0]  dips
);
	logic                   selected      =       0,
	                        downloading_q =       0,
	                        bad           =       0;
	logic [15:0]            count         =       0;
	localparam logic [15:0] ROM_INDEX     =   16'd0;
	localparam logic [15:0] GAME_INDEX    =   16'd1;
	localparam logic [15:0] DIP_INDEX     = 16'd254;

	// MRA game IDs: 0 (War of the Worlds) to 1 (Boxing Bugs).
	localparam logic [7:0] MRA_ID_BOXINGB = 8'h01;

	// Game selection loads fallback DIP settings. Main writes the MRA or saved
	// operator settings at index 254 before releasing the machine from reset.
	localparam logic [7:0] DIP_BOXINGB = 8'hef;  // 1C/1C, 3 cannons, 50k bonus, demo sound on.
	localparam logic [7:0] DIP_WOTW    = 8'hfc;  // 1C/1C, 3 gunners, long shield, demo sound off.
	logic  [7:0]           dips_q      = DIP_WOTW;
	assign                 dips        = dips_q;

	wire program_download = download && index == ROM_INDEX;
	wire select_game      = download && wr && index == GAME_INDEX;

	// Delay game ID and DIP writes sampled during reset by two source clocks
	// to match the release of platform_reset_src. A write in the current cycle
	// takes priority. hps_io separates writes to different indices by at least
	// six source clocks.
	typedef struct packed {
		logic       select_game, valid_game, write_dips;
		logic [7:0] data;
	} metadata_t;
	metadata_t metadata_in,
	           metadata_q  = '0,
	           metadata_qq = '0,
	           metadata;
	assign     metadata_in = {select_game, addr == 0 && data <= MRA_ID_BOXINGB,
	                          download && wr && index == DIP_INDEX && addr == 0, data};
	always_ff @(posedge clk) begin
		metadata_q  <= reset ? metadata_in : '0;
		metadata_qq <= metadata_q;
	end
	assign metadata = (metadata_in.select_game || metadata_in.write_dips) ? metadata_in
	                                                                      : metadata_qq;
	// Index 0 loads program_rom in ccpu.sv through the rom_wr write enable.
	localparam logic [15:0] BOXINGB_ROM_BYTES = 16'd32768;
	localparam logic [15:0] WOTW_ROM_BYTES    = 16'd16384;
	wire   [15:0]           program_size      = boxing ? BOXINGB_ROM_BYTES : WOTW_ROM_BYTES;
	wire   [15:0]           expected          = downloading_q ? count : 16'd0;

	assign rom_wr = program_download && wr && selected && addr == {11'd0, expected} &&
	                expected < program_size;

	always_ff @(posedge clk) begin
		downloading_q <= program_download;
		if (program_download && !downloading_q) begin
			loaded <= 0;
			count  <= 0;
			bad    <= 0;
		end
		if (program_download && wr) begin
			if (rom_wr) count <= expected + 1'd1;
			else        bad   <= 1;
		end
		if (!program_download && downloading_q) loaded <= selected && !bad && count == program_size;
		if (metadata.select_game) begin
			selected <= metadata.valid_game;
			boxing   <= metadata.data == MRA_ID_BOXINGB;
			dips_q   <= metadata.data == MRA_ID_BOXINGB ? DIP_BOXINGB : DIP_WOTW;
			loaded   <= 0;
		end
		if (metadata.write_dips) dips_q <= metadata.data;
		if (reset) begin
			selected      <= 0;
			boxing        <= 0;
			loaded        <= 0;
			downloading_q <= 0;
			count         <= 0;
			bad           <= 0;
			dips_q        <= DIP_WOTW;
		end
	end
endmodule

`default_nettype wire
