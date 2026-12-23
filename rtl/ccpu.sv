// ============================================================================
// Cinematronics CCPU instruction engine for 4/8/16/32 KB program boards.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// SystemVerilog implementation by Videodr0me, based on Zonn Moore's Reference Guide
// and Aaron Giles' MAME CCPU.
//
// - DV sets G8 immediately. The schematic connects G8 pin 5 (sheet 6) to F10 pin 2 (sheet 5),
//   so JDR sees a busy flag MAME does not emulate. Zonn Moore's guide says JDR reads clear
//   for eleven clocks.
// - PROCEED releases the frame wait. If CST is missed, C8 resets the CPU when frame_proceed
//   falls (/PROCEED rises). The board's deadline differs from MAME's three-frame timeout.
// - In a run of one-cycle instructions the board adds a wait on every second fetch,
//   a delay MAME ignores.
// - If A and B are zero, NRM hangs on the board, a case MAME does not emulate (16-shift limit).
// - OUT uses either accumulator and DV preserves both. MAME does not support the board's
//   OUT from B and overwrites both accumulators on DV.
// - Q12.4 fractional endpoints and stationary-dot detection (A == X && B == Y) before delta shift.
//
// References:
// - CPU schematic 72-10626-02, sheets 1, 5 and 6. E8 PROM CRC32 791ec9e1.
// - CPU schematic 72-11142-02, sheets 1, 4, 5 and 6 (clock, J14/F14 PROMs and draw timer).
// - Zonn Moore, Cinematronics CPU Programmer's Reference Guide, v1.0.
// ============================================================================

`default_nettype none

module ccpu #(
	parameter int ROM_ADDR_WIDTH      =   15,
	parameter bit ROM_WAIT_STATES     = 1'b1,
	parameter bit NORMALIZE_ZERO_HANG = 1'b1,
	parameter bit VECTOR_TIMER        = 1'b1
) (
	input  wire                              clk,
	input  wire                              reset,
	input  wire                              ce,
	input  wire                              frame_proceed,
	input  wire                              rom_wr,
	input  wire         [ROM_ADDR_WIDTH-1:0] rom_addr,
	input  wire         [7:0]                rom_data,
	input  wire         [1:0]                rom_mode, // 0=8 KB mirrored, 1=4 KB, 2=16 KB, 3=32 KB
	input  wire                              external_input_enable,
	input  wire                              external_input,
	output wire  signed [11:0]               x_register,
	input  wire         [23:0]               input_bits,
	output logic                             output_strobe,
	output logic        [2:0]                output_address,
	output logic                             output_bit,
	output logic                             vector_strobe,
	output wire                              vector_issue,
	output wire  signed [11:0]               vector_x0,    vector_y0,    vector_x1,    vector_y1,
	output logic signed [15:0]               vector_x0_q4, vector_y0_q4, vector_x1_q4, vector_y1_q4,
	output logic                             vector_is_dot,
	output logic        [4:0]                vector_shift,
	output wire                              data_we, cpu_clear,
	output wire         [7:0]                data_addr,
	output wire         [11:0]               data_wdata,
	output logic                             waiting,
	output logic                             retired
);

	import ccpu_vector_pkg::*;
	logic  [15:0] pc, pc_d;
	logic  [11:0] a, a_d, b, b_d, j, j_d, x, x_d, y, y_d;
	logic  [7:0]  i,     i_d;
	logic  [3:0]  p,     p_d;
	logic  [4:0]  t,     t_d;
	logic         acc_b, acc_b_d;
	logic         a0,      a0_d,      nc,          nc_d;
	logic         lt,      lt_d,      eq,          eq_d;
	logic         mi_next, mi_next_d, mi_nextnext, mi_nextnext_d;
	logic         waiting_d;
	logic         watchdog, proceed_q;
	wire          watchdog_reset = ce && proceed_q && !frame_proceed && watchdog;
	logic  [4:0]  cycles_left, cycles_d;
	logic  [7:0]  opcode,      auxiliary;
	logic  [11:0] ram_data;
	logic  [7:0]  ram_address;
	logic         ram_write;
	logic  [11:0] ram_write_data;
	logic  [15:0] auxiliary_address;
	logic         execute;
	logic         fetch_single, fetch_refill, normalize_hang;
	logic  [3:0]  draw_delay;
	logic  [12:0] draw_ticks;
	logic         drawing;
	// Sheet 6: G8 (74LS107) sets DRAWING (JDR) immediately on DV and holds it high
	// across F8's 10-clock DAC settling delay plus the E6/D6/C6 timer (4096 - preload).
	assign drawing = VECTOR_TIMER && (draw_delay != 0 || draw_ticks != 0);

	(* ramstyle = "M10K" *) logic [7:0]  program_rom [0:(1 << ROM_ADDR_WIDTH)-1];
	(* ramstyle = "M10K" *) logic [11:0] data_ram    [0:255];
	integer init_index;
	initial begin
		for (init_index = 0; init_index < 256; init_index = init_index + 1)
			data_ram[init_index] = 12'd0;
	end

	// The 8 KB board omits logical A12; 4, 16 and 32 KB boards decode contiguous bytes.
	function automatic [ROM_ADDR_WIDTH-1:0] rom_index(input logic [15:0] address);
		case (rom_mode)
			2'd0: rom_index = ROM_ADDR_WIDTH'({address[13], address[11:0]});
			2'd1: rom_index = ROM_ADDR_WIDTH'(address[11:0]);
			2'd2: rom_index = ROM_ADDR_WIDTH'(address[13:0]);
			2'd3: rom_index = ROM_ADDR_WIDTH'(address[14:0]);
		endcase
	endfunction
	assign x_register = x;
	assign vector_x0  = vector_x0_q4[15:4];
	assign vector_y0  = vector_y0_q4[15:4];
	assign vector_x1  = vector_x1_q4[15:4];
	assign vector_y1  = vector_y1_q4[15:4];
	function automatic [11:0] asr12(input logic [11:0] value);
		asr12 = {value[11], value[11:1]};
	endfunction

	always_comb begin
		auxiliary_address = pc + 16'd1;
		if (opcode == 8'he2 || opcode == 8'hf2) auxiliary_address = {pc[15:12], acc_b ? b : a};
		ram_address = i;
		if ((opcode[7:4] >= 4'h6) && (opcode[7:4] <= 4'hd)) ram_address = {p, opcode[3:0]};
	end

	// Port A reads the opcode at pc. On the next clock, port B reads the auxiliary
	// ROM byte and data_ram reads the address selected by the opcode.
	// Execution can start on the third clock after pc changes. Consecutive CCPU
	// enables are 10 unpaused 50 MHz clocks apart (5 MHz from 20 MHz / 4).
	// During download, port A forwards rom_data on rom_wr. After reset the board
	// clock divider allows both reads to complete before the first CCPU enable.
	wire [ROM_ADDR_WIDTH-1:0] port_a_address = rom_wr ? rom_addr : rom_index(pc);
	always @(posedge clk) begin
		if (rom_wr) program_rom[port_a_address] <= rom_data;
		if (rom_wr) opcode <= rom_data;
		else        opcode <= program_rom[port_a_address];
		auxiliary <= program_rom[rom_index(auxiliary_address)];
		ram_data  <= data_ram[ram_address];
		if (execute && ram_write) data_ram[ram_address] <= ram_write_data;
	end

	logic        [11:0] acc, operand, compare_acc;
	logic        [12:0] result_ext;
	logic               standard_op, store_acc, branch, toggle_acc;
	logic        [4:0]  instruction_cycles;
	logic               out_valid_d, vec_valid_d;
	logic signed [12:0] delta_x,     delta_y;
	logic signed [16:0] stop_x_q4,   stop_y_q4;

	assign data_we    = execute && ram_write;
	assign data_addr  = ram_address;
	assign data_wdata = ram_write_data;
	assign cpu_clear  = reset || watchdog_reset;

	// DV copies the color latched by OUT6 into the vector command.
	assign vector_issue = execute && vec_valid_d;
	assign execute      = ce && !reset && !watchdog_reset && !waiting && !normalize_hang &&
	                      (cycles_left == 0);
	always_comb begin
		pc_d = pc + 16'd1;
		a_d  = a;
		b_d  = b;
		i_d  = i;
		j_d  = j;
		p_d  = p;
		x_d  = x;
		y_d  = y;
		t_d  = t;
		a0_d = a0;
		nc_d = nc;
		lt_d = lt;
		eq_d = eq;
		// MI history advances per instruction; JMI tests mi_next.
		mi_next_d          = mi_nextnext;
		waiting_d          = waiting;
		acc                = acc_b ? b : a;
		compare_acc        = acc;
		operand            = {8'd0, opcode[3:0]};
		result_ext         = 13'd0;
		standard_op        =  1'b0;
		store_acc          =  1'b1;
		branch             =  1'b0;
		toggle_acc         =  1'b0;
		instruction_cycles =  5'd1;
		ram_write          =  1'b0;
		ram_write_data     = acc;
		out_valid_d        = 1'b0;
		vec_valid_d        = 1'b0;
		delta_x            = $signed({a[11], a}) - $signed({x[11], x});
		delta_y            = $signed({b[11], b}) - $signed({y[11], y});
		// Preserve four fractional bits for presentation before endpoint rounding.
		stop_x_q4 = $signed({x[11], x, 4'b0000}) + ($signed({delta_x, 4'b0000}) >>> t);
		stop_y_q4 = $signed({y[11], y, 4'b0000}) + ($signed({delta_y, 4'b0000}) >>> t);

		case (opcode[7:4])
			4'h0:                               begin
				operand     = {opcode[3:0], 8'd0};
				result_ext  = {1'b0, operand};
				standard_op = 1'b1;
			end
			4'h1:                               begin
				operand     = {11'd0,
				     input_bits[acc_b ? (5'd16 + {2'd0, opcode[2:0]}) : {1'b0, opcode[3:0]}]};
				result_ext  = {1'b0, operand};
				standard_op = 1'b1;
			end
			4'h2, 4'h3:                         begin
				if (opcode[3:0] == 0) begin
					operand            = {4'd0, auxiliary};
					pc_d               = pc + 16'd2;
					instruction_cycles = 5'd3;
				end
				result_ext  = opcode[4] ? ({1'b0, acc} + {1'b0, ~operand} + 13'd1)
				                        : ({1'b0, acc} + {1'b0, operand});
				standard_op = 1'b1;
			end
			4'h4:                               begin
				j_d                = {auxiliary[3:0], auxiliary[7:4], opcode[3:0]};
				pc_d               = pc + 16'd2;
				instruction_cycles = 5'd3;
			end
			4'h5:                               begin
				toggle_acc         = !opcode[3];
				instruction_cycles = 5'd2;
				case (opcode[2:0])
					3'd0:    begin branch = 1'b1; instruction_cycles = 5'd4; end
					3'd1:    branch = external_input_enable ? external_input : mi_next;
					3'd2:    branch = drawing;
					3'd3:    branch = lt;
					3'd4:    branch = eq;
					3'd5:    branch = nc;
					3'd6:    branch = a0;
					default: branch = 1'b0;
				endcase
				if (branch) begin
					pc_d               = {(opcode == 8'h50) ? p : pc[15:12], j};
					instruction_cycles = 5'd4;
				end
			end
			4'h6, 4'h7, 4'ha, 4'hb, 4'hc, 4'hd: begin
				i_d                = {p, opcode[3:0]};
				operand            = ram_data;
				instruction_cycles = opcode[7:4] == 4'hd ? 5'd2 : 5'd3;
				case (opcode[7:4])
					4'h6:       begin
						result_ext  = {1'b0, acc} + {1'b0, operand};
						standard_op = 1'b1;
					end
					4'h7, 4'hb: begin
						result_ext  = {1'b0, acc} + {1'b0, ~operand} + 13'd1;
						standard_op = 1'b1;
						store_acc   = opcode[7:4] != 4'hb;
					end
					4'ha:       begin result_ext = {1'b0, operand}; standard_op = 1'b1; end
					4'hc:       i_d       = ram_data[7:0];
					default:    ram_write = 1'b1;
				endcase
			end
			4'h8:                               p_d         = opcode[3:0];
			4'h9:                               out_valid_d = 1'b1;
			default:                            begin
				case (opcode[3:0])
					4'h0:                   begin
						if (opcode[4]) begin x_d = a; y_d = b; end
						else vec_valid_d = 1'b1;
					end
					4'h1:                   begin
						if (opcode[4]) i_d = ram_data[7:0]; else j_d = ram_data;
						instruction_cycles = 5'd3;
					end
					4'h2:                   begin
						operand            = {4'd0, auxiliary};
						result_ext         = {1'b0, operand};
						standard_op        = 1'b1;
						pc_d               = pc + 16'd2;
						instruction_cycles = 5'd7;
					end
					4'h3:                   begin
						operand            = ram_data;
						a0_d               = a[0];
						compare_acc        = (acc_b || a[0]) ? b : a;
						lt_d               = operand < compare_acc;
						eq_d               = operand == compare_acc;
						instruction_cycles = 5'd2;
						if (!acc_b) begin
							a_d        = {b[0], a[11:1]};
							b_d        = asr12(b);
							result_ext = {1'b0, a[0] ? b_d : a} + {1'b0, operand};
							if (a[0]) b_d = result_ext[11:0];
						end else begin
							b_d        = asr12(b);
							result_ext = {1'b0, b_d} + {1'b0, operand};
							if (a[0]) b_d = result_ext[11:0];
						end
						nc_d = !result_ext[12];
					end
					4'h4:                   begin
						// NRM stops at the first bit11/bit9 mismatch in either word.
						casez ((a ^ {a[9:0], 2'b00}) | (b ^ {b[9:0], 2'b00}))
							12'b1???????????: t_d =  5'd0;
							12'b01??????????: t_d =  5'd1;
							12'b001?????????: t_d =  5'd2;
							12'b0001????????: t_d =  5'd3;
							12'b00001???????: t_d =  5'd4;
							12'b000001??????: t_d =  5'd5;
							12'b0000001?????: t_d =  5'd6;
							12'b00000001????: t_d =  5'd7;
							12'b000000001???: t_d =  5'd8;
							12'b0000000001??: t_d =  5'd9;
							12'b00000000001?: t_d = 5'd10;
							12'b000000000001: t_d = 5'd11;
							default:          t_d = 5'd16;
						endcase
						a_d                = a << t_d;
						b_d                = b << t_d;
						instruction_cycles = 5'd1 + t_d;
					end
					4'h5:                   begin
						waiting_d = !frame_proceed;
					end
					4'h6:                   begin ram_write = 1'b1; instruction_cycles = 5'd2; end
					4'h7, 4'h8, 4'h9, 4'ha: begin
						operand            = ram_data;
						standard_op        = 1'b1;
						instruction_cycles = 5'd2;
						case (opcode[3:0])
							4'h7:    begin
								result_ext = {1'b0, acc} + {1'b0, operand};
							end
							4'h8:    begin
								result_ext         = {1'b0, acc} + {1'b0, ~operand} + 13'd1;
								instruction_cycles = 5'd3;
							end
							4'h9:    result_ext = {1'b0, acc & operand};
							default: result_ext = {1'b0, operand};
						endcase
					end
					default:                begin
						operand     = {opcode[3:0], opcode[7:4], opcode[3:0]};
						standard_op = 1'b1;
						case (opcode[3:0])
							4'hb:    result_ext = {1'b0, acc_b ? asr12(b) : {1'b0, a[11:1]}};
							4'hc:    result_ext = {1'b0, acc[10:0], 1'b0};
							4'hd:    result_ext = {1'b0, asr12(acc)};
							4'he:    begin
								result_ext = {1'b0, acc_b ? asr12(b) : {b[0], a[11:1]}};
								if (!acc_b) b_d = asr12(b);
							end
							default: begin
								result_ext = {1'b0, acc[10:0], 1'b0};
								if (!acc_b) b_d = {b[10:0], 1'b0};
							end
						endcase
						if (opcode[3:0] != 4'hd)
							result_ext[12] = ({1'b0, acc} + {1'b0, operand}) > 13'h0fff;
					end
				endcase
			end
		endcase
		if (standard_op) begin
			a0_d = a[0];
			lt_d = operand < acc;
			eq_d = operand == acc;
			nc_d = !result_ext[12];
			if (store_acc) begin
				if (acc_b) b_d = result_ext[11:0]; else a_d = result_ext[11:0];
			end
		end
		mi_nextnext_d = acc_b ? b_d[11] : a_d[11];
		acc_b_d       = toggle_acc ? !acc_b : 1'b0;
		cycles_d      = instruction_cycles - 5'd1;
		// Consecutive one-cycle instructions alternate an extra fetch cycle.
		// Longer instructions clear the alternation.
		if (ROM_WAIT_STATES && fetch_single && instruction_cycles == 5'd1) cycles_d = 5'd1;
		// Direct STA takes two clocks. J14/F14 (schematic 72-11142-02, sheets 4-5) add a third
		// only at an odd ROM address after a taken jump or LKP, a condition MAME ignores.
		if (ROM_WAIT_STATES && fetch_refill && pc[0] && opcode[7:4] == 4'hd) cycles_d = 5'd2;
	end

	always_ff @(posedge clk) begin
		output_strobe <= 1'b0;
		vector_strobe <= 1'b0;
		retired       <= 1'b0;
		if (reset || watchdog_reset) begin
			pc             <= 0;
			a              <= 0;
			b              <= 0;
			i              <= 0;
			j              <= 0;
			p              <= 0;
			x              <= 0;
			y              <= 0;
			t              <= 0;
			acc_b          <= 0;
			a0             <= 0;
			nc             <= 0;
			lt             <= 0;
			eq             <= 0;
			mi_next        <= 0;
			mi_nextnext    <= 0;
			waiting        <= 0;
			watchdog       <= 0;
			proceed_q      <= 0;
			cycles_left    <= 0;
			fetch_single   <= 0;
			fetch_refill   <= 0;
			normalize_hang <= 0;
			draw_delay     <= 0;
			draw_ticks     <= 0;
			output_address <= 0;
			output_bit     <= 0;
			vector_x0_q4   <= 0;
			vector_y0_q4   <= 0;
			vector_x1_q4   <= 0;
			vector_y1_q4   <= 0;
			vector_is_dot  <= 0;
			vector_shift   <= 0;
		end else begin
			if (ce && VECTOR_TIMER) begin
				if (draw_delay != 0) begin
					draw_delay <= draw_delay - 4'd1;
					if (draw_delay == 4'd1) vector_strobe <= 1'b1;
				end else if (draw_ticks != 0) draw_ticks <= draw_ticks - 13'd1;
			end
			if (ce) begin
				proceed_q <= frame_proceed;
				if (frame_proceed && !proceed_q) watchdog <= 1'b1;
				if (frame_proceed)               waiting  <= 1'b0;
			end
			if (ce && cycles_left != 0) cycles_left <= cycles_left - 5'd1;
			if (execute) begin
				pc          <= pc_d;
				a           <= a_d;
				b           <= b_d;
				i           <= i_d;
				j           <= j_d;
				p           <= p_d;
				x           <= x_d;
				y           <= y_d;
				t           <= t_d;
				acc_b       <= acc_b_d;
				a0          <= a0_d;
				nc          <= nc_d;
				lt          <= lt_d;
				eq          <= eq_d;
				mi_next     <= mi_next_d;
				mi_nextnext <= mi_nextnext_d;
				waiting     <= waiting_d;
				// CPU sheet 5, C8: CST (0xF7) clears the watchdog within the PROCEED window.
				if (opcode == 8'hf7) watchdog <= 0;
				cycles_left  <= cycles_d;
				retired      <= 1'b1;
				fetch_single <= instruction_cycles == 5'd1 && !fetch_single;
				fetch_refill <= branch || opcode == 8'he2 || opcode == 8'hf2;
				if (NORMALIZE_ZERO_HANG && (opcode == 8'he4 || opcode == 8'hf4) && a == 0 && b == 0)
					normalize_hang <= 1'b1;
				// Following CPU schematic 72-10626-02 (page 1): B6 inverts selected
				// accumulator bus K0 into F2.
				output_strobe  <= out_valid_d;
				output_address <= opcode[2:0];
				output_bit     <= !acc[0];
				if (!VECTOR_TIMER) vector_strobe <= vec_valid_d;
				if (vec_valid_d) begin
					vector_shift  <= t;
					vector_x0_q4  <= {x, 4'b0000};
					vector_y0_q4  <= {y, 4'b0000};
					vector_x1_q4  <= stop_x_q4[15:0];
					vector_y1_q4  <= stop_y_q4[15:0];
					vector_is_dot <= (a == x) && (b == y);
					// The hardware timer runs independently of renderer service.
					if (VECTOR_TIMER) begin
						draw_delay <= 4'd10;
						draw_ticks <= vector_timer_ticks(t);
					end
				end
			end
		end
	end
endmodule

`default_nettype wire
