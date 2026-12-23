// ============================================================================
// CineColor CCPU Machine and RGB Color Adapter.
// Based on the conventional JMI CCPU (schematic 72-10626-02) and David Fish's
// 81-11517-01 RGB color converter reconstruction.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// I4/H4/G4 divide 5 MHz by 131072 for a 38.147 Hz refresh rate (26.2144 ms per frame).
// F4 generates PROCEED for frame waits and the C8 watchdog. The board's PROCEED window
// differs from MAME's vblank timing.
// Rising OUT6 latches X in U18/U19. DV copies the resulting RGB code.
// ============================================================================

`default_nettype none

module ccpu_color_machine (
	input  wire                clk, reset, pause, boxing,
	input  wire                rom_wr,
	input  wire         [14:0] rom_addr,
	input  wire          [7:0] rom_data,
	input  wire         [15:0] inputs,
	input  wire          [7:0] switches,
	output logic         [7:0] sound_latch,
	output logic        [11:0] color,
	output wire signed  [15:0] x0, y0, x1, y1,
	output wire          [4:0] shift,
	output wire                dot, draw,
	output logic         [7:0] dial_offset,
	output logic               frame_done
);
	logic  [3:0] phase;
	logic [16:0] frame_count;
	// H2 divides 20 MHz by four, so one CCPU enable every ten 50 MHz clocks gives 5 MHz.
	// The crystal on schematics 72-10626-02 and 72-11142-02 differs from MAME's 19.923 MHz.
	// Note intervals measured in an original cabinet recording of Boxing Bugs were 0.4% shorter.
	localparam logic [3:0] CCPU_DIV_MAX = 4'd9;

	// F4 asserts /PROCEED (active low; modeled active high) during the final eighth of the frame.
	// First active count = 7/8 * 131072 = 114688 (0x1C000)
	localparam logic [16:0] PROCEED_FIRST = 17'd7 << 14;

	wire ce = !pause && phase == CCPU_DIV_MAX;
	always_ff @(posedge clk) begin
		frame_done <= 0;
		if (reset) begin
			phase       <= 0;
			frame_count <= 0;
		end else if (!pause) begin
			phase <= ce ? 4'd0 : phase + 4'd1;
			if (ce) begin
				frame_count <= frame_count + 1'd1;
				frame_done  <= frame_count == PROCEED_FIRST;
			end
		end
	end

	wire signed [11:0] x_register;
	wire               out_wr, out_bit, vector_issue;
	logic       [11:0] latched_color;
	wire         [2:0] out_addr;
	logic              coin, coin_n_q;
	always_ff @(posedge clk) begin
		if (reset) begin
			// F2 retains its outputs on a CCPU watchdog reset. Machine reset starts them
			// low, asserting the sound triggers until the game initializes the latch.
			sound_latch   <= 0;
			color         <= 0;
			latched_color <= 0;
			coin          <= 0;
			coin_n_q      <= 1;
		end else begin
			coin_n_q <= switches[7];
			if (vector_issue)             color <= latched_color;
			if (coin_n_q && !switches[7]) coin  <= 1;
			if (out_wr) begin
				sound_latch[out_addr] <= out_bit;
				if (out_addr == 3'd5 && out_bit && !sound_latch[5]) coin <= 1'b0;
				// The low, middle and high X nibbles are active-low red, green and blue levels
				// (latched by U18/U19 into inverting LM318N summing stages U20/U22/U21).
				if (out_addr == 3'd6 && out_bit && !sound_latch[6])
					latched_color <= ~{x_register[3:0], x_register[7:4], x_register[11:8]};
			end
		end
	end

	wire        data_we, cpu_clear;
	wire [7:0]  data_addr;
	wire [11:0] data_wdata;

	// Boxing Bugs doubles the spinner count and adds RAM[0x24] to form the cannon angle.
	// Directional aim subtracts the same offset before setting the counter.
	always_ff @(posedge clk) begin
		if (cpu_clear) dial_offset <= 8'd0;
		else if (data_we && data_addr == 8'h24) dial_offset <= data_wdata[7:0];
	end

	ccpu #(.ROM_ADDR_WIDTH(15)) cpu (
		.clk                  (clk),
		.reset                (reset),
		.ce                   (ce),
		.frame_proceed        (&frame_count[16:14]),
		.rom_wr               (rom_wr),
		.rom_addr             (rom_addr),
		.rom_data             (rom_data),
		.rom_mode             (boxing ? 2'd3 : 2'd2),
		.external_input_enable(1'b0),
		.external_input       (1'b0),
		.input_bits           ({!coin, switches[6:0], inputs}),
		.x_register           (x_register),
		.output_strobe        (out_wr),
		.output_address       (out_addr),
		.output_bit           (out_bit),
		.vector_strobe        (draw),
		.vector_issue         (vector_issue),
		.vector_is_dot        (dot),
		.vector_shift         (shift),
		.vector_x0_q4         (x0),
		.vector_y0_q4         (y0),
		.vector_x1_q4         (x1),
		.vector_y1_q4         (y1),
		.vector_x0            (),
		.vector_y0            (),
		.vector_x1            (),
		.vector_y1            (),
		.data_we              (data_we),
		.data_addr            (data_addr),
		.data_wdata           (data_wdata),
		.cpu_clear            (cpu_clear),
		.waiting              (),
		.retired              ()
	);
endmodule

`default_nettype wire
