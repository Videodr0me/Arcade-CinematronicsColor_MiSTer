// ============================================================================
// CCPU Color Walker
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Transform signed Q12.4 CCPU endpoints and walk each stroke with Bresenham's
// algorithm, emitting visible RGB444 samples and beam steps for vfb_beam_energy.
// ============================================================================

`default_nettype none

module ccpu_color_walker #(
	parameter integer FIFO_BITS = 9
) (
	input  wire                clk, reset, boxing,
	input  wire  signed [15:0] x0, y0, x1, y1,
	input  wire         [11:0] color,
	input  wire          [4:0] shift,
	input  wire                draw, dot, frame_done,
	input  wire         [11:0] width, height,
	input  wire          [2:0] orientation,
	input  wire                wide, ready, walk_enable,
	output wire         [10:0] pixel_x, pixel_y,
	output wire         [11:0] pixel_color,
	output wire          [7:0] pixel_dot_ticks,
	output wire                pixel_dot, pixel_dwell, pixel_on, pixel_stroke_start, eof,
	output logic signed [22:0] step_x, step_y
);
	import ccpu_vector_pkg::*;
	typedef struct packed {
		logic               draw, dot, eof;
		logic        [11:0] color;
		logic         [4:0] shift;
		logic signed [15:0] x0, y0, x1, y1;
	} stroke_t;
	localparam integer DEPTH = 1 << FIFO_BITS;
	(* ramstyle = "M10K, no_rw_check" *) logic [$bits(stroke_t)-1:0] queue [0:DEPTH-1];
	logic [FIFO_BITS-1:0] wr_ptr, rd_ptr;
	logic [FIFO_BITS:0]   used;
	stroke_t              stroke;
	typedef enum logic [2:0] {
		ST_IDLE, ST_PRODUCT, ST_TRANSFORM, ST_PREPARE, ST_DRAW, ST_FRAME
	} state_t;
	state_t state;
	// Mode changes invalidate the active projection; flush queued strokes with the walker.
	wire    walk_reset = reset || !walk_enable;
	wire    full       = used[FIFO_BITS];
	// Draws and EOFs share the FIFO. Keeping renderer backpressure off the CCPU
	// preserves the original hardware timing. If the FIFO fills, a rejected draw
	// loses a stroke and a rejected EOF merges drawings until the next accepted EOF.
	// At full, a simultaneous pop reads the write address, so the push stays disabled.
	// Saturation tests check ordered drain and recovery at the next accepted EOF.
	wire    push = !walk_reset && !full && (draw || frame_done);
	wire    pop  = state == ST_IDLE && used != 0 && !walk_reset;
	always_ff @(posedge clk) begin
		if (walk_reset) begin
			wr_ptr <= 0;
			rd_ptr <= 0;
			used   <= 0;
		end else begin
			if (push) begin
				queue[wr_ptr] <= {draw, dot, frame_done, color, shift, x0, y0, x1, y1};
				wr_ptr        <= wr_ptr + 1'd1;
			end
			if (pop) begin
				stroke <= queue[rd_ptr];
				rd_ptr <= rd_ptr + 1'd1;
			end
			case ({push, pop})
				2'b10:   used <= used + 1'd1;
				2'b01:   used <= used - 1'd1;
				default: ;
			endcase
		end
	end

	// Reference spans in game coordinates are 1024 x 788 for Boxing Bugs and 1023 x 767 for Worlds.
	// The Q12.4 center is half the span times 16. Only the raster bounds clip the projected stroke.
	// The Q15 gain ROM maps the spans to 31/32 in Normal and 7/8 in Wide.
	localparam int BOXINGB_SPAN_X = 1024,
	               BOXINGB_SPAN_Y =  788;
	localparam int WOTW_SPAN_X    = 1023,
	               WOTW_SPAN_Y    =  767;
	logic [31:0]   gains [0:31];
	initial begin
		for (int k = 0; k < 32; k++) begin
			int w, h, nx, ny, vx, vy;
			case (k[1:0])
				0: begin w = 720;  h = 240;  end
				1: begin w = 720;  h = 480;  end
				2: begin w = 960;  h = 720;  end
				3: begin w = 1440; h = 1080; end
			endcase
			nx = k[4] ? BOXINGB_SPAN_X : WOTW_SPAN_X;
			ny = k[4] ? BOXINGB_SPAN_Y : WOTW_SPAN_Y;
			// A quarter turn maps game X to screen height. On a 4:3 display,
			// game Y spans 3/4 of that height, or 9/16 of the screen width.
			vx = k[3] ? h - 1 : w - 1;
			vy = k[3] ? (w * 9 / 16) - 1 : h - 1;
			if (k[2]) begin
				vx = ((vx * 7 + 4) / 8) * 32768;
				vy = ((vy * 7 + 4) / 8) * 32768;
			end else begin
				// Round game X down to whole intervals. Use the full pixel extent on
				// game Y to favor taller score digits even when the axes swap.
				vx = (vx * 31 / 32) * 32768;
				vy = (vy + 1) * 31 * 32768 / 32;
			end
			gains[k] = {16'((vx + nx/2)/nx), 16'((vy + ny/2)/ny)};
		end
	end
	wire         [1:0]  mode = height == 1080 ? 2'd3 :
	                           height == 720 ? 2'd2 :
	                               height == 480 ? 2'd1 : 2'd0;
	wire                swap = vfb_control_pkg::orientation_swaps_axes(orientation);
	logic        [31:0] gain_q;
	logic        [11:0] width_q, height_q;
	logic        [2:0]  orientation_q;
	logic               boxing_q;
	wire  signed [16:0] cx = boxing_q ? 17'(BOXINGB_SPAN_X * 8) : 17'(WOTW_SPAN_X * 8);
	wire  signed [16:0] cy = boxing_q ? 17'(BOXINGB_SPAN_Y * 8) : 17'(WOTW_SPAN_Y * 8);
	logic signed [33:0] ax, ay, bx, by;
	wire                swap_q = vfb_control_pkg::orientation_swaps_axes(orientation_q);
	wire                flip_x = vfb_control_pkg::orientation_flips_x(orientation_q);
	wire                flip_y = vfb_control_pkg::orientation_flips_y(orientation_q);
	function automatic logic signed [15:0] raster_axis(
		input logic signed [33:0] product, input logic [11:0] size, input logic flip
	);
		logic signed [34:0] centered;
		// size/2 includes the half-pixel rounding bias for (size-1)/2.
		centered = $signed({1'b0, size, 18'd0}) + (flip ? -(35'(product)) : 35'(product));
		return 16'(centered >>> 19);
	endfunction

	// Following CPU schematic 72-10626-02 sheet 6 (74S288 PROM at E8), stroke velocity and dot
	// dwell use the hardware E8 clocks, contrary to MAME (fixed line intensity, shift-scaled dots).
	// Velocity is in DAC units per CCPU clock. The renderer's unity reference is 36/51.
	// Its reciprocal numerator is round(65536 * 51 / 36) = 92843.
	// The shortest E8 interval needs a 15-bit table entry.
	// Boxing Bugs text is at 18/51 and WotWc text at 24/51.
	logic [14:0] reciprocal [0:31];
	initial for (int k = 0; k < 32; k++)
		reciprocal[k] = 15'((92843 + int'(vector_timer_ticks(5'(k))) / 2) /
		                    int'(vector_timer_ticks(5'(k))));
	logic signed [32:0] vx_product, vy_product;
	function automatic logic signed [22:0] beam_step(input logic signed [32:0] product);
		if (product >= 33'sd1048576) return 23'sd524288;
		if (product <= -33'sd1048576) return -23'sd524288;
		return 23'(product >>> 1);
	endfunction

	logic signed [15:0] x, y, end_x, end_y;
	logic signed [16:0] dx, dy, err;
	logic signed [1:0]  dir_x, dir_y;
	logic        [7:0]  dot_ticks_q;
	wire         [12:0] raw_dot_ticks = vector_timer_ticks(stroke.shift);
	wire  signed [16:0] abs_dx        = (end_x >= x) ? 17'(end_x) - 17'(x) : 17'(x) - 17'(end_x);
	wire  signed [16:0] abs_dy        = (end_y >= y) ? 17'(end_y) - 17'(y) : 17'(y) - 17'(end_y);
	wire  signed [17:0] twice         = {err, 1'b0};
	wire                move_x        = twice >= -(18'(dy));
	wire                move_y        = twice <= 18'(dx);
	wire                visible       = x >= 0 && y >= 0 && x < $signed({1'b0, width_q}) &&
	                                    y < $signed({1'b0, height_q});
	logic               first_visible;
	always_ff @(posedge clk) begin
		if (walk_reset)               first_visible <= 1'b0;
		else if (state == ST_PREPARE) first_visible <= 1'b1;
		else if (pixel_on)            first_visible <= 1'b0;
	end

	assign pixel_stroke_start = pixel_on && first_visible;
	assign pixel_x            = x[10:0];
	assign pixel_y            = y[10:0];
	assign pixel_color        = stroke.color;
	assign pixel_dot_ticks    = dot_ticks_q;
	assign pixel_dot          = stroke.dot;
	// pixel_dot_ticks carries the E8 dwell time in CCPU clocks, saturated at 255.
	// Moving strokes have no extra endpoint hold.
	assign pixel_dwell = 1'b0;
	assign pixel_on    = !walk_reset && state == ST_DRAW && visible && ready;
	assign eof         = !walk_reset && state == ST_FRAME && ready;

	always_ff @(posedge clk) begin
		if (walk_reset) begin
			state       <= ST_IDLE;
			step_x      <=    0;
			step_y      <=    0;
			dot_ticks_q <= 8'd0;
		end else begin
			case (state)
				ST_IDLE:      if (pop) begin
					gain_q        <= gains[{boxing, swap, wide, mode}];
					width_q       <= width;
					height_q      <= height;
					orientation_q <= orientation;
					boxing_q      <= boxing;
					state         <= ST_PRODUCT;
				end
				ST_PRODUCT:   begin
					ax         <= (17'(stroke.x0) - cx) * $signed({1'b0, gain_q[31:16]});
					bx         <= (17'(stroke.x1) - cx) * $signed({1'b0, gain_q[31:16]});
					ay         <= (cy - 17'(stroke.y0)) * $signed({1'b0, gain_q[15:0]});
					by         <= (cy - 17'(stroke.y1)) * $signed({1'b0, gain_q[15:0]});
					vx_product <= (17'(stroke.x1) - 17'(stroke.x0)) *
					              $signed({1'b0, reciprocal[stroke.shift]});
					vy_product <= (17'(stroke.y1) - 17'(stroke.y0)) *
					              $signed({1'b0, reciprocal[stroke.shift]});
					if (stroke.draw && stroke.color != 0) state <= ST_TRANSFORM;
					else                                  state <= stroke.eof ? ST_FRAME : ST_IDLE;
				end
				ST_TRANSFORM: begin
					x      <= raster_axis(swap_q ? ay : ax, width_q, flip_x);
					end_x  <= raster_axis(swap_q ? by : bx, width_q, flip_x);
					y      <= raster_axis(swap_q ? ax : ay, height_q, flip_y);
					end_y  <= raster_axis(swap_q ? bx : by, height_q, flip_y);
					step_x <= beam_step(vx_product);
					step_y <= beam_step(vy_product);
					state  <= ST_PREPARE;
				end
				ST_PREPARE:   begin
					dx          <= abs_dx;
					dy          <= abs_dy;
					err         <= abs_dx - abs_dy;
					dir_x       <= end_x >= x ? 2'sd1 : -2'sd1;
					dir_y       <= end_y >= y ? 2'sd1 : -2'sd1;
					dot_ticks_q <= stroke.dot ?
					               ((raw_dot_ticks > 13'd255) ? 8'd255 : raw_dot_ticks[7:0]) :
					               8'd0;
					state       <= ST_DRAW;
				end
				ST_DRAW:      if (ready || !visible) begin
					if (x == end_x && y == end_y) begin
						state <= stroke.eof ? ST_FRAME : ST_IDLE;
					end else begin
						if (move_x) x <= x + 16'(dir_x);
						if (move_y) y <= y + 16'(dir_y);
						err <= err - (move_x ? dy : 17'sd0) + (move_y ? dx : 17'sd0);
					end
				end
				ST_FRAME:     if (ready) state <= ST_IDLE;
				default:      state            <= ST_IDLE;
			endcase
		end
	end
endmodule

`default_nettype wire
