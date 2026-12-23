// ============================================================================
// Cinematronics E8 normalization timer, CPU board sheet 6.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
// ============================================================================

`default_nettype none

package ccpu_vector_pkg;

	// E8 sets the beam time to 4096 - preload clocks. F8 adds ten busy clocks.
	// H6 delays INTENSIFY by eight clocks without changing its width.
	// MAME does not model the board's timer. It uses fixed line intensity and shift-scaled dots.
	// E8 CRC32 791ec9e1. For shifts >= 8, even shifts give 11 clocks and odd shifts give 3.
	function automatic logic [12:0] vector_timer_ticks(input logic [4:0] shift);
		case (shift)
			5'd0:    vector_timer_ticks = 13'd4096;
			5'd1:    vector_timer_ticks = 13'd1024;
			5'd2:    vector_timer_ticks =  13'd424;
			5'd3:    vector_timer_ticks =  13'd198;
			5'd4:    vector_timer_ticks =   13'd98;
			5'd5:    vector_timer_ticks =   13'd51;
			5'd6:    vector_timer_ticks =   13'd28;
			5'd7:    vector_timer_ticks =   13'd17;
			default: vector_timer_ticks = shift[0] ? 13'd3 : 13'd11;
		endcase
	endfunction
endpackage

`default_nettype wire
