// ============================================================================
// Capture the display size at startup and on F4.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
// ============================================================================

`default_nettype none

module cinecolor_display_size (
	input  wire         clk_render,
	input  wire         init_reset,
	input  wire         main_ready,
	input  wire         direct_video,
	input  wire         timeout,
	input  wire         retry_toggle,
	input  wire  [11:0] hdmi_width,
	input  wire  [11:0] hdmi_height,
	output logic [11:0] width  = 12'd0,
	output logic [11:0] height = 12'd0
);
	// sys_top registers both dimensions on CLK_VIDEO. Its Direct Video mux
	// can change asynchronously. Qualify two matching samples of the pair.
	(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
	logic [23:0] size_meta  = 24'd0,
	             size_sync  = 24'd0;
	logic [23:0] size_prev  = 24'd0;
	logic        retry_seen =  1'b0;

	// Interlaced cropping needs at least one complete pair of lines.
	wire size_valid = size_sync == size_prev && size_sync[23:12] > 12'd200 &&
	                  size_sync[11:0] >= 12'd2;
	wire waiting    = height == 12'd0;

	always_ff @(posedge clk_render) begin
		size_meta  <= {hdmi_width, hdmi_height};
		size_sync  <= size_meta;
		size_prev  <= size_sync;
		retry_seen <= retry_toggle;
	end

	// A PLL unlock can stop clk_render. The reset releases synchronously after relock.
	// Main can limit the scaler window after measuring DE, so only an explicit
	// retry replaces an accepted size. A failed retry leaves both axes intact.
	always_ff @(posedge clk_render or posedge init_reset) begin
		if (init_reset) begin
			width  <= 12'd0;
			height <= 12'd0;
		end else if (main_ready && (waiting || retry_toggle != retry_seen)) begin
			// A logical height of 240 selects 480i in Auto. Zero width disables cropping.
			if (direct_video)            {width, height} <= {12'd0, 12'd240};
			else if (size_valid)         {width, height} <= size_sync;
			else if (waiting && timeout) {width, height} <= {12'd0, 12'd240};
		end
	end
endmodule

`default_nettype wire
