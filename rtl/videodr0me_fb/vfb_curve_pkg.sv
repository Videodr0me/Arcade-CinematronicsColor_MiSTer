// ============================================================================
// Constant functions for building display curves at elaboration.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
// ============================================================================

`default_nettype none

package vfb_curve_pkg;

	localparam int FLUX_LINEAR = 0,
	               FLUX_ENCODE = 1;
	localparam int SPILL_RED   = 2,
	               SPILL_GREEN = 3,
	               SPILL_BLUE  = 4;

	function automatic [255:0] ipow(input integer x, n);
		begin
			ipow = 256'(x) ** n;
		end
	endfunction

	// Round (a/b)*(x/y)^(m/n) to nearest, with ties up. For ROM construction only.
	// The result is at least k when (2*a)^n*x^m >= ((2*k-1)*b)^n*y^m.
	function automatic [15:0] curve(input integer a, b, x, y, m, n, bits);
		logic   [255:0] scale, threshold;
		integer         k,     result;
		begin
			threshold = ipow(2 * a, n) * ipow(x, m);
			scale     = ipow(y, m);
			result    = 0;
			for (int bitpos = bits - 1; bitpos >= 0; bitpos = bitpos - 1) begin
				k = result | (1 << bitpos);
				if (ipow((2 * k - 1) * b, n) * scale <= threshold) result = k;
			end
			curve = result[15:0];
		end
	endfunction

	localparam int GUN_EXP_SQUARE = 2 * 4;

	function automatic logic [9:0] gun_curve(
		input logic [7:0] idx,
		input integer     exponent_quarters
	);
		integer level;
		level     = int'(idx[4:0]) * (8 + int'(idx[7:5]));
		gun_curve = 10'(curve(255, 1, level, 255, exponent_quarters, 4, 10));
	endfunction

	// F(idx) = min(1023, round(255 * (gun * (8 + brightness) / 255)^exp)),
	// indexed by {bloom_exp[1:0], brightness[2:0], gun[4:0]} (0..1023):
	//   bloom_exp = 2'd0 -> exp = 2.50 (default)
	//   bloom_exp = 2'd1 -> exp = 2.25
	//   bloom_exp = 2'd2 -> exp = 2.00
	//   bloom_exp = 2'd3 -> exp = 1.50
	function automatic [9:0] bloom(input integer i);
		integer m;
		begin
			case (i >> 8)
				0:       m = 10;
				1:       m =  9;
				2:       m = GUN_EXP_SQUARE;
				default: m = 6;
			endcase
			bloom = gun_curve(i[7:0], m);
		end
	endfunction

	// Encode integer linear light to an 8-bit gamma-2.2 code, within one code of rounding.
	// vfb_flux selects addresses 0..255, 288..511 and 576..1023 for steps of 1, 8 and 32.
	// Gaps allow direct bit slicing. Full-scale input 16384 selects entry 1023.
	function automatic [7:0] encode_lut(input integer i);
		integer x;
		begin
			x          = i < 256 ? i : i < 512 ? (i - 256) * 8 + 4 : (i - 512) * 32 + 16;
			encode_lut = 8'(curve(255, 1, x, 16384, 5, 11, 8));
		end
	endfunction

	// Gamma 2.2 linearization rounds (scale / 10000) * (i / 255)^2.2 for i = 0..255.
	function automatic [15:0] linear_lut(input integer i, scale);
		linear_lut = curve(scale, 10000, i, 255, 11, 5, 16);
	endfunction

	function automatic logic [15:0] curve_value(input int id, i);
		case (id)
			FLUX_LINEAR: curve_value = linear_lut(i, 16384 * 10000);
			FLUX_ENCODE: curve_value = {8'd0, encode_lut(i)};
			SPILL_RED:   curve_value = linear_lut(i, 65536 * 2126);
			SPILL_GREEN: curve_value = linear_lut(i, 65536 * 7152);
			SPILL_BLUE:  curve_value = linear_lut(i, 65536 * 722);
			default:     curve_value = '0;
		endcase
	endfunction
endpackage

`default_nettype wire
