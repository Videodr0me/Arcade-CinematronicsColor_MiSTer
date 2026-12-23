// ============================================================================
// CineColor spinner input from encoders, paddles, mouse, D-pad and analog sticks.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The ROM doubles the U16/U17 count at 0x0F48 and adds RAM[0x24] to get
// the cannon angle in RAM[0x25]. One turn takes 128 counts. The cannon
// turns clockwise as the count decreases.
// ============================================================================

`default_nettype none

module cinecolor_spinner #(
	parameter integer CLK_HZ = 50_000_000
) (
	input  wire        clk,
	input  wire        reset,
	input  wire        pause,
	input  wire  [8:0] spinner_0,
	input  wire  [8:0] spinner_1,
	input  wire  [7:0] paddle_0,
	input  wire  [7:0] paddle_1,
	input  wire [24:0] ps2_mouse,
	input  wire [15:0] analog_l_0,
	input  wire [15:0] analog_r_0,
	input  wire [15:0] analog_l_1,
	input  wire [15:0] analog_r_1,
	input  wire        dpad_left,
	input  wire        dpad_right,
	input  wire  [1:0] stick_mode,
	input  wire  [3:0] sensitivity,
	input  wire        direction_reverse,
	input  wire  [7:0] dial_offset,
	output logic [7:0] dial = 8'd0
);
	localparam [1:0] MODE_LR_SPEED    = 2'd0;
	localparam [1:0] MODE_DIRECTIONAL = 2'd1;
	localparam [1:0] MODE_CIRCULAR    = 2'd2;
	localparam [1:0] MODE_OFF         = 2'd3;

	localparam integer        RATE_CYCLES   = CLK_HZ / 200;
	localparam integer        RATE_W        = $clog2(RATE_CYCLES);
	localparam integer        RATE_LAST_INT = RATE_CYCLES - 1;
	localparam [RATE_W-1:0]   RATE_LAST     = RATE_LAST_INT[RATE_W-1:0];
	localparam [9:0]          ENTER_RAD     =   10'd28;
	localparam [9:0]          EXIT_RAD      =   10'd20;
	localparam signed [15:0]  AIM_HYST      = 16'sd384; // 0.75 spinner count

	function automatic logic [8:0] abs8(input logic signed [7:0] val);
		logic signed [8:0] ext;
		begin
			ext  = {val[7], val};
			abs8 = ext[8] ? $unsigned(-ext) : $unsigned(ext);
		end
	endfunction

	function automatic logic [9:0] stick_norm(input logic [15:0] st, input logic horizontal);
		logic [8:0] ax, ay;
		begin
			ax         = abs8($signed(st[7:0]));
			ay         = horizontal ? 9'd0 : abs8($signed(st[15:8]));
			stick_norm = (ax >= ay) ? {1'b0, ax} + {2'd0, ay[8:1]} : {1'b0, ay} + {2'd0, ax[8:1]};
		end
	endfunction

	// Little movement near center, then triple the slope beyond 50.
	// At 1x, 256 rotary units produce one spinner count per 200 Hz tick.
	function automatic logic [8:0] turn_speed(input logic [8:0] magnitude);
		logic [8:0] extra, rate;
		begin
			extra      = (magnitude > 9'd50) ? magnitude - 9'd50 : 9'd0;
			rate       = ({1'b0, magnitude} > EXIT_RAD) ? magnitude - 9'd16 + (extra << 1) : 9'd0;
			turn_speed = (rate > 9'd256) ? 9'd256 : rate;
		end
	endfunction

	// Scale signed encoder and angular deltas in sixteenths (1x = 16, 4x = 64).
	function automatic logic signed [22:0] scale_delta(
		input logic signed [15:0] ang_delta,
		input logic         [3:0] sens
	);
		logic signed [22:0] e;
		begin
			e = {{7{ang_delta[15]}}, ang_delta};
			case (sens)
				4'd0:    scale_delta = e <<< 4;
				4'd1:    scale_delta = (e <<< 4) + (e <<< 2);
				4'd2:    scale_delta = (e <<< 4) + (e <<< 3);
				4'd3:    scale_delta = (e <<< 5) - (e <<< 2);
				4'd4:    scale_delta = e <<< 5;
				4'd5:    scale_delta = (e <<< 5) + (e <<< 4);
				4'd6:    scale_delta = e <<< 6;
				4'd7:    scale_delta = e;
				4'd8:    scale_delta = e <<< 1;
				4'd9:    scale_delta = (e <<< 1) + e;
				4'd10:   scale_delta = e <<< 2;
				4'd11:   scale_delta = (e <<< 2) + (e <<< 1);
				4'd12:   scale_delta = e <<< 3;
				4'd13:   scale_delta = (e <<< 3) + (e <<< 1);
				4'd14:   scale_delta = (e <<< 3) + (e <<< 2);
				default: scale_delta = (e <<< 4) - (e <<< 1);
			endcase
		end
	endfunction

	logic [1:0]        arm          = 2'd0;
	logic [RATE_W-1:0] rate_cnt     =   '0;
	wire               sample       = (rate_cnt == RATE_LAST);
	logic [6:0]        last_cfg     = 7'd0;
	wire  [6:0]        cur_cfg      = {stick_mode, sensitivity, direction_reverse};
	wire               switching    = (last_cfg != cur_cfg);
	wire               armed        = (arm == 2'd3);
	wire               restart_ctrl = reset || pause || switching || !armed;

	wire signed [11:0] enc_half_q;
	cinecolor_spinner_events events (
		.clk       (clk),
		.reset     (reset),
		.armed     (armed),
		.restart   (restart_ctrl),
		.spinner_0 (spinner_0),
		.spinner_1 (spinner_1),
		.paddle_0  (paddle_0),
		.paddle_1  (paddle_1),
		.ps2_mouse (ps2_mouse),
		.enc_half_q(enc_half_q)
	);

	logic signed  [5:0] enc_rem  = 6'sd0; // symmetric residual in -31..+31
	logic         [7:0] enc_turn =  8'd0;

	wire signed [15:0] enc_delta   = {{4{enc_half_q[11]}}, enc_half_q};
	wire signed [22:0] enc_product = scale_delta(enc_delta, sensitivity);
	wire signed [17:0] enc_scaled  = $signed(enc_product[17:0]) +
	                                 $signed({{12{enc_rem[5]}}, enc_rem});
	wire        [17:0] enc_abs     = enc_scaled[17] ? $unsigned(-enc_scaled)
	                                                : $unsigned(enc_scaled);
	// The spinner counter wraps modulo 256. Keep eight quotient bits and the signed remainder.
	wire         [7:0] enc_q_low  = enc_abs[12:5];
	wire signed  [5:0] enc_r_mag  = $signed({1'b0, enc_abs[4:0]});
	wire         [7:0] enc_step8  = ((enc_scaled[17]) ^ direction_reverse) ? enc_q_low
	                                                                       : (8'd0 - enc_q_low);
	wire signed  [5:0] enc_rem_nx = enc_scaled[17] ? -enc_r_mag : enc_r_mag;

	// Rank by horizontal travel in L/R Speed and by deadzone radius in polar modes.
	wire        stick_speed = stick_mode == MODE_LR_SPEED;
	wire  [9:0] norm_l0     = stick_norm(analog_l_0, stick_speed);
	wire  [9:0] norm_r0     = stick_norm(analog_r_0, stick_speed);
	wire  [9:0] norm_l1     = stick_norm(analog_l_1, stick_speed);
	wire  [9:0] norm_r1     = stick_norm(analog_r_1, stick_speed);
	wire [15:0] best_p0     = (norm_r0 > norm_l0) ? analog_r_0 : analog_l_0;
	wire  [9:0] norm_p0     = (norm_r0 > norm_l0) ? norm_r0 : norm_l0;
	wire [15:0] best_p1     = (norm_r1 > norm_l1) ? analog_r_1 : analog_l_1;
	wire  [9:0] norm_p1     = (norm_r1 > norm_l1) ? norm_r1 : norm_l1;
	wire        take_p1     = norm_p1 > norm_p0;
	wire  [1:0] stick_owner = {take_p1, take_p1 ? (norm_r1 > norm_l1) : (norm_r0 > norm_l0)};
	wire [15:0] stick       = take_p1 ? best_p1 : best_p0;

	wire signed [7:0] stick_x = $signed(stick[7:0]);
	wire signed [7:0] stick_y = $signed(stick[15:8]);
	wire        [8:0] abs_x   = abs8(stick_x);
	wire        [8:0] abs_y   = abs8(stick_y);
	wire        [9:0] radius  = take_p1 ? norm_p1 : norm_p0;

	wire signed [15:0] speed_step    = $signed({7'd0, turn_speed(abs_x)});
	wire               stick_off     = stick_mode == MODE_OFF;
	wire               stick_rot     = (stick_mode == MODE_CIRCULAR);
	wire               stick_dir     = (stick_mode == MODE_DIRECTIONAL);
	wire               stick_neutral = stick_off || (radius <= EXIT_RAD);

	logic               stick_ready   = 1'b0;
	logic               stick_engaged = 1'b0;
	logic               angle_valid   = 1'b0;
	logic         [1:0] sampled_owner, last_angle_owner;
	logic        [15:0] sampled_stick  =  16'd0;
	logic         [7:0] sampled_offset =   8'd0;
	logic        [15:0] last_angle_cw  =  16'd0;
	logic               rot_pending    =   1'b0;
	logic signed [15:0] rot_delta_q    = 16'sd0;
	logic signed [12:0] rotary_rem     = 13'sd0; // symmetric residual in -4095..+4095

	// Suppress MiSTer's analog-to-D-pad mirrored Left/Right while stick is live.
	wire        stick_active = !stick_neutral &&
	                           (stick_speed || radius >= ENTER_RAD || stick_engaged);
	logic [1:0] dpad_blocked = 2'd0;
	wire  [1:0] dpad_raw     = {dpad_left, dpad_right};
	wire  [1:0] dpad_clean   = dpad_raw & ~dpad_blocked & {2{!stick_active}};

	// D-Pad turn: 150 counts/s at 1x (0.75 * 200 Hz), scaled by sensitivity.
	// Each 200 Hz tick adds 3 * s_num / 64 counts. The half-step preload gives
	// quick first-tap response and zero reversal lag.
	logic [5:0] dpad_acc       = 6'd32;
	logic       dpad_dir       =  1'b0;
	logic       dpad_held      =  1'b0;
	wire        dpad_live      = (dpad_clean[0] ^ dpad_clean[1]);
	wire        dpad_left_only = dpad_clean[1];
	// Scaling a unit step gives the selected sensitivity numerator over 16.
	wire  [6:0] s_num     = 7'(scale_delta(16'sd1, sensitivity));
	wire  [7:0] dpad_inc  = ({s_num, 1'b0}) + {1'b0, s_num}; // 3..192
	wire  [5:0] dpad_base = (dpad_held && (dpad_dir == dpad_left_only)) ? dpad_acc : 6'd32;
	wire  [7:0] dpad_sum  = {2'd0, dpad_base} + dpad_inc;    // max 63 + 192 = 255
	wire  [7:0] dpad_step = {6'd0, dpad_sum[7:6]};
	wire  [7:0] dpad_turn = (!sample || !dpad_live) ? 8'd0 :
	                        (dpad_left_only ^ direction_reverse) ? dpad_step : (8'd0 - dpad_step);

	wire        cordic_busy, cordic_done;
	wire [15:0] angle_cw;

	// At 1x, a full stick rotation gives 256 spinner counts or two cannon revolutions.
	// Circular mode scales delta_cw by the sensitivity numerator over 4096
	// and carries a signed remainder from -4095 to +4095.
	wire signed [15:0] delta_cw     = $signed(angle_cw - last_angle_cw);
	wire signed [22:0] rot_scaled   = scale_delta(rot_delta_q, sensitivity) +
	                                  $signed({{10{rotary_rem[12]}}, rotary_rem});
	wire        [22:0] rot_abs      = rot_scaled[22] ? $unsigned(-rot_scaled)
	                                                 : $unsigned(rot_scaled);
	wire         [7:0] rot_q_low    = rot_abs[19:12];
	wire signed [12:0] rot_r_mag    = $signed({1'b0, rot_abs[11:0]});
	wire         [7:0] rotary_turn  = rot_pending ?
	                                  ((rot_scaled[22] ^ direction_reverse) ? rot_q_low
	                                                                        : (8'd0 - rot_q_low)) :
	                                  8'd0;
	wire signed [12:0] rotary_rem_n = rot_scaled[22] ? -rot_r_mag : rot_r_mag;

	// angle_ccw[15:8] uses the angle units of Boxing Bugs RAM[0x25].
	// Right, up, left and down are 0, 64, 128 and 192.
	// Direction Reversed adds half a turn so the stick aims the glove instead of the cannon.
	wire        [15:0] angle_ccw    = (16'd0 - angle_cw) + (direction_reverse ? 16'h8000 : 16'd0);
	wire        [15:0] tgt_fine     = angle_ccw - {dial_offset, 8'd0};
	wire        [15:0] tgt_rounded  = tgt_fine + 16'd256;
	wire         [6:0] tgt_dial     = tgt_rounded[15:9];
	wire signed [15:0] aim_fine_err = $signed(tgt_fine - {dial[6:0], 9'd0});
	wire               aim_outside  = !angle_valid || (aim_fine_err > AIM_HYST) ||
	                                  (aim_fine_err < -AIM_HYST);
	wire         [6:0] aim_diff7    = tgt_dial - dial[6:0];
	wire         [7:0] aim_turn     = (cordic_done && stick_dir &&
	                                   aim_outside) ? {aim_diff7[6], aim_diff7} : 8'd0;

	wire polar_recalc = !angle_valid || (sampled_stick != stick) ||
	                    (sampled_owner != stick_owner) ||
	                    (stick_dir && sampled_offset != dial_offset);

	wire sample_stick = !stick_off && sample && stick_ready && !cordic_busy;
	wire launch_polar = sample_stick && !stick_neutral && !stick_speed &&
	                    (stick_engaged || radius >= ENTER_RAD) && polar_recalc;
	cinecolor_spinner_polar polar (
		.clk     (clk),
		.restart (restart_ctrl),
		.launch  (launch_polar),
		.abs_x   (abs_x),
		.abs_y   (abs_y),
		.x_neg   (stick_x[7]),
		.y_neg   (stick_y[7]),
		.busy    (cordic_busy),
		.done    (cordic_done),
		.angle_cw(angle_cw)
	);

	always_ff @(posedge clk) begin
		last_cfg <= cur_cfg;

		if (reset) begin
			arm              <=   2'd0;
			rate_cnt         <=     '0;
			dpad_blocked     <=   2'd0;
			dpad_acc         <=  6'd32;
			dpad_dir         <=   1'b0;
			dpad_held        <=   1'b0;
			enc_rem          <=  6'sd0;
			enc_turn         <=   8'd0;
			stick_ready      <=   1'b0;
			stick_engaged    <=   1'b0;
			angle_valid      <=   1'b0;
			sampled_stick    <=  16'd0;
			sampled_owner    <=   2'd0;
			last_angle_owner <=   2'd0;
			sampled_offset   <=   8'd0;
			last_angle_cw    <=  16'd0;
			rot_pending      <=   1'b0;
			rot_delta_q      <= 16'sd0;
			rotary_rem       <= 13'sd0;
			dial             <=   8'd0;
		end else begin
			if (arm != 2'd3) arm <= arm + 2'd1;

			dpad_blocked <= dpad_raw & (dpad_blocked | {2{stick_active || switching || pause}});

			if (restart_ctrl) begin
				rate_cnt      <=    '0;
				dpad_acc      <= 6'd32;
				dpad_held     <=  1'b0;
				enc_rem       <= 6'sd0;
				enc_turn      <=  8'd0;
				stick_ready   <= stick_neutral;
				stick_engaged <=   1'b0;
				angle_valid   <=   1'b0;
				rot_pending   <=   1'b0;
				rot_delta_q   <= 16'sd0;
				rotary_rem    <= 13'sd0;
			end else begin
				rate_cnt <= sample ? '0 : (rate_cnt + 1'd1);
				if (stick_neutral) stick_ready <= 1'b1;

				if (enc_half_q != 12'sd0) begin
					enc_rem  <= enc_rem_nx;
					enc_turn <= enc_step8;
				end else begin
					enc_turn <= 8'd0;
				end

				// D-Pad fractional accumulator (updated at 200 Hz sample rate).
				if (sample) begin
					if (dpad_live) begin
						dpad_acc  <= dpad_sum[5:0];
						dpad_dir  <= dpad_left_only;
						dpad_held <= 1'b1;
					end else begin
						dpad_acc  <= 6'd32;
						dpad_held <=  1'b0;
					end
				end

				// Circular and L/R Speed share the signed fractional accumulator.
				if (rot_pending) begin
					rot_pending <= 1'b0;
					rotary_rem  <= rotary_rem_n;
				end

				// L/R Speed uses X deflection for turn rate. Circular uses changes in stick angle.
				// Directional targets the absolute cannon/glove angle by subtracting dial_offset
				// so the ROM reads the counter as that angle (updating on stick or offset change).
				if (sample_stick) begin
					if (stick_neutral) begin
						stick_engaged <=   1'b0;
						angle_valid   <=   1'b0;
						rotary_rem    <= 13'sd0;
					end else if (stick_speed) begin
						if (sampled_owner != stick_owner || rot_delta_q[15] != stick_x[7])
							rotary_rem <= 13'sd0;
						sampled_owner <= stick_owner;
						rot_delta_q   <= stick_x[7] ? -speed_step : speed_step;
						rot_pending   <= 1'b1;
					end else if (launch_polar) begin
						stick_engaged  <= 1'b1;
						sampled_stick  <= stick;
						sampled_owner  <= stick_owner;
						sampled_offset <= dial_offset;
					end
				end

				if (cordic_done) begin
					last_angle_cw    <= angle_cw;
					last_angle_owner <= sampled_owner;
					angle_valid      <= 1'b1;
					if (stick_rot) begin
						if (angle_valid && sampled_owner == last_angle_owner) begin
							rot_delta_q <= delta_cw;
							rot_pending <= 1'b1;
						end else begin
							rotary_rem <= 13'sd0;
						end
					end
				end

				dial <= dial + enc_turn + rotary_turn + aim_turn + dpad_turn;
			end
		end
	end
endmodule

`default_nettype wire
