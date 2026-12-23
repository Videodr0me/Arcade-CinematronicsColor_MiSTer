// ============================================================================
// Packed RGB555 beam-energy representation and overlap/peak helpers.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// At unity gain the renderer stores each 4-bit DAC code unchanged in a 5-bit channel.
// Word bit 15 marks a fresh pixel for inter-frame composition.
// ============================================================================

`default_nettype none

package vfb_rgb_energy_pkg;
	// Packed {R[14:10], G[9:5], B[4:0]} 5-bit per-channel beam energy.
	typedef logic [14:0] energy_t;

	// Approximate gamma-aware addition at crossings with a shift and an add.
	// Order each channel independently before calling overlap_ordered.
	// Add half the weaker value, rounded down, to the stronger. Clamp each sum to 31.
	function automatic energy_t overlap_ordered(input energy_t stronger, weaker);
		logic [5:0] sum;
		for (int i = 0; i < 3; i++) begin
			sum                       = {1'b0, stronger[i*5 +: 5]} + {2'b00, weaker[i*5+1 +: 4]};
			overlap_ordered[i*5 +: 5] = sum[5] ? 5'd31 : sum[4:0];
		end
	endfunction

	function automatic logic [4:0] peak(input energy_t e);
		logic [4:0] rg;
		begin
			rg   = e[14:10] >= e[9:5] ? e[14:10] : e[9:5];
			peak = rg >= e[4:0] ? rg : e[4:0];
		end
	endfunction
endpackage

`default_nettype wire
