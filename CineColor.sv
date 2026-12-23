// ============================================================================
// Cinematronics Color for MiSTer
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Boxing Bugs and War of the Worlds (color), Cinematronics, 1981.
// ============================================================================

module emu
(
	`include "sys/emu_ports.vh"
);

	`include "build_id.v"
	import vfb_control_pkg::*;
	import cinecolor_config_pkg::*;

	logic  [127:0] status;
	logic  [31:0]  joystick_0;
	logic  [31:0]  joystick_1;
	logic  [31:0]  joystick;
	logic  [15:0]  analog_l_0, analog_l_1;
	logic  [15:0]  analog_r_0, analog_r_1;
	logic  [8:0]   spinner_0,  spinner_1;
	logic  [7:0]   paddle_0,   paddle_1;
	logic  [24:0]  ps2_mouse;
	logic  [1:0]   buttons;
	logic          direct_video;
	wire   [21:0]  gamma_bus;
	assign         gamma_bus[21] = 1'b0;

	logic         ioctl_download;
	logic         ioctl_wr;
	logic  [26:0] ioctl_addr;
	logic   [7:0] ioctl_dout;
	logic  [15:0] ioctl_index;
	wire          rom_download = ioctl_download && (ioctl_index == 16'd0);

	wire        clk_source = CLK_50M;
	logic       clk_render;
	logic       pll_locked;
	(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
	logic [1:0] platform_reset_pipe = 2'b11,
	            pll_ready_pipe      = 2'b00;
	always_ff @(posedge clk_source or posedge RESET) begin
		if (RESET) platform_reset_pipe <= 2'b11;
		else       platform_reset_pipe <= {platform_reset_pipe[0], 1'b0};
	end
	always_ff @(posedge clk_source or negedge pll_locked) begin
		if (!pll_locked) pll_ready_pipe <= 2'b00;
		else             pll_ready_pipe <= {pll_ready_pipe[0], 1'b1};
	end
	wire platform_reset_src = platform_reset_pipe[1];
	wire pll_ready_src      = pll_ready_pipe[1];

	wire  [127:0]          main_status, stored_status;
	tri   [35:0]           extension_bus;
	wire                   settings_commit, settings_echo, settings_clear,
	                       capture_reply, settings_valid;
	wire                   reply_pending, profile_info_req;
	wire  [7:0]            profile_info;
	wire  [10:0]           ps2_key;
	wire  [15:0]           menu_mask;
	wire  [1:0]            profile_resolution, auto_resolution;
	wire                   auto_height_valid;
	wire                   display_timeout, display_retry_toggle;
	wire  [2:0]            video_override;
	wire                   applied_120hz;
	vfb_profile_settings_t resolved_settings;
	logic                  video_supports_120hz, video_field;
	logic                  video_mode_restart, video_mode_toggle, video_freeze;
	logic                  rom_loaded,         rom_wr,            boxing;
	logic [15:0]           cabinet_inputs;
	logic [7:0]            switches, sound_latch, dial_offset;
	wire                   stick_enabled = status[STICK_MODE_LSB +: 2] != 2'd3;
	logic [15:0]           osd_menu_mask;
	always_comb begin
		osd_menu_mask                     = menu_mask;
		osd_menu_mask[MASK_BOXINGB]       = boxing;
		osd_menu_mask[MASK_STICK_ENABLED] = stick_enabled;
	end
	cinecolor_status_guard status_guard (
		.clk_sys       (clk_source),
		.ext_bus       (extension_bus),
		.incoming      (main_status),
		.reply_pending (reply_pending),
		.reply_zero    (status == 128'd0),
		.stored        (stored_status),
		.commit        (settings_commit),
		.echo          (settings_echo),
		.clear_settings(settings_clear),
		.capture       (capture_reply),
		.settings_valid(settings_valid)
	);

	// Register the menu feedback before the profile controller samples it at 50 MHz.
	logic [1:0] menu_resolution_q      = RES_480P;
	logic [1:0] menu_auto_resolution_q = RES_480P;
	logic       menu_auto_valid_q      = 1'b0;
	logic       menu_freeze_q          = 1'b1,
	            menu_120hz_q           = 1'b0;

	always_ff @(posedge clk_render) begin
		menu_resolution_q      <= profile_resolution;
		menu_auto_resolution_q <= auto_resolution;
		menu_auto_valid_q      <= auto_height_valid;
		menu_freeze_q          <= video_freeze;
		menu_120hz_q           <= video_supports_120hz;
	end

	wire main_ready = settings_valid && !stored_status[ST_MAIN_RESET];

	cinecolor_profile_control profile_control (
		.clk_sys             (clk_source),
		.reset               (platform_reset_src || !pll_ready_src || rom_download),
		.commit              (settings_commit),
		.echo                (settings_echo),
		.clear_settings      (settings_clear),
		.stored              (stored_status),
		.incoming            (main_status),
		.main_ready          (main_ready),
		.settings_ready      (settings_valid && rom_loaded && !rom_download),
		.game                (boxing ? GAME_BOXINGB : GAME_WOTW),
		.video_resolution    (menu_resolution_q),
		.auto_resolution     (menu_auto_resolution_q),
		.auto_height_valid   (menu_auto_valid_q),
		.video_freeze        (menu_freeze_q),
		.video_supports_120hz(menu_120hz_q),
		.osd_open            (OSD_STATUS),
		.rescue_combo        (joystick[8] && joystick[5]),
		.ps2_key             (ps2_key),
		.custom_1_settings   (),
		.custom_2_settings   (),
		.resolved_settings   (resolved_settings),
		.profile             (),
		.video_override      (video_override),
		.applied_120hz       (applied_120hz),
		.display_timeout     (display_timeout),
		.display_retry_toggle(display_retry_toggle),
		.status              (status),
		.reply_pending       (reply_pending),
		.custom_editable     (),
		.menu_mask           (menu_mask),
		.info_req            (profile_info_req),
		.info                (profile_info)
	);

	localparam CONF_STR = {
		"CineColor;;",
		"-;",
		"P1,Video Profiles & Effects;",
		"hEP1O[14:12],Profile,80s Cruise Control,80s Overdrive,Neon Knockout,A Bug's Eye,Custom 1,Custom 2,A Touch of CRT;",
		"HEP1O[14:12],Profile,80s Cruise Control,80s Overdrive,Neon Knockout,A Martian's Eye,Custom 1,Custom 2,A Touch of CRT;",
		// Fixed profiles 0-3 and 6 show their description and Custom footer.
		"HBP1-;",
		"H9hAhBP1-;",

		"H9HAHBP1-,Bright vectors bloom with;",
		"H9HAHBP1-,soft halos into the black;",
		"H9HAHBP1-,void. Lively motion. Colors;",
		"H9HAHBP1-,of the past. Crossing beams;",
		"H9HAHBP1-,bring back the magic glow;",
		"H9HAHBP1-,of a color vector tube.;",

		"h9HAHBP1-,Step into the glowing;",
		"h9HAHBP1-,nostalgia of your mind.;",
		"h9HAHBP1-,This is how you remember;",
		"h9HAHBP1-,the arcade years after your;",
		"h9HAHBP1-,last quarter. Hotter;",
		"h9HAHBP1-,phosphor and brighter;",
		"h9HAHBP1-,sparks with trails that;",
		"h9HAHBP1-,linger longer in the dark.;",

		"H9hAHBP1-,Lights out. Voltage way up.;",
		"H9hAHBP1-,Everything burns like neon;",
		"H9hAHBP1-,tubes. Every boxing punch;",
		"H9hAHBP1-,and tripod blast scatters;",
		"H9hAHBP1-,vivid sparks and bright;",
		"H9hAHBP1-,ribbons of color across;",
		"H9hAHBP1-,the dark.;",

		"h9hAHBP1-,The beam cuts loose across;",
		"h9hAHBP1-,the tube. Massive halos;",
		"h9hAHBP1-,flare around every blast;",
		"h9hAHBP1-,and colors shift if viewed;",
		"h9hAHBP1-,through different eyes;",
		"h9hAHBP1-,until the next flash hits.;",
		"h9hAHBP1-;",
		"h9hAHBP1-,      Epilepsy warning;",
		"h9hAHBP1-,    excessive flashing;",
		"h9hAHBP1-,       bright lights;",

		"H9hAhBP1-,Modern clarity with just a;",
		"H9hAhBP1-,touch of smoothness. Subtle;",
		"H9hAhBP1-,bloom and a faint halo;",
		"H9hAhBP1-,soften the brightest lines;",
		"H9hAhBP1-,while vectors and text stay;",
		"H9hAhBP1-,crisp and clean.;",

		"HBP1-;",
		"HBP1-,For advanced settings;",
		"HBP1-,select Custom Profiles 1/2;",
		"H9hAhBP1-;",
		"H9hAhBP1-,For advanced settings;",
		"H9hAhBP1-,select Custom Profiles 1/2;",
		"hCH9P1O[27:25],> Dot Scale,1x,1.5x,2x,2.5x,3x,4x,5x;",
		"hCH9P1O[18:16],> Brightness,8,9,10,11,12,13,14,15;",
		"hCH9D7P1O[33:31],> Bloom Width,Off,Thin,Tight,Soft,Normal,Broad,Wide-,Wide;",
		"hCH9H5D7P1O[36:34],> Bloom Curve,Minimal,Min+,Mild,Mild+,Moderate,Mod+,Strong-,Strong;",
		"hCH9D7P1O[39:37],> Halo,Off,0.25x,0.33x,0.5x,0.75x,1.0x,1.25x,1.5x;",
		"hCH9H6D7P1O[42:40],> Halo Curve,Minimal,Min+,Mild,Mild+,Moderate,Mod+,Strong-,Strong;",
		"hCH9H6D7P1O[44:43],> Halo Spread,Original,Wide 1,Wide 2,Focus;",
		"hCH9H6D7P1O[47:45],> Halo Compression,Off,2,4,6,8,16,24,32;",
		"hCH9H6D7P1O[48],> Halo Grid,16x16,8x8;",
		"hCH9P1O[29:28],> Inter-Frame Decay,Off,Short,Medium,Long;",
		"hCH9D7P1O[22],> Color Space,Original,WG6100->709;",
		"hCH9D7P1O[21:19],> Color Channels,RGB,RBG,GRB,GBR,BRG,BGR,B/W,Flux;",
		"hCH9D7P1O[24:23],> Slot Mask,Off,Mild,Medium,Max;",
		"hCh9P1O[91:89],> Dot Scale,1x,1.5x,2x,2.5x,3x,4x,5x;",
		"hCh9P1O[82:80],> Brightness,8,9,10,11,12,13,14,15;",
		"hCh9D7P1O[97:95],> Bloom Width,Off,Thin,Tight,Soft,Normal,Broad,Wide-,Wide;",
		"hCh9H5D7P1O[100:98],> Bloom Curve,Minimal,Min+,Mild,Mild+,Moderate,Mod+,Strong-,Strong;",
		"hCh9D7P1O[103:101],> Halo,Off,0.25x,0.33x,0.5x,0.75x,1.0x,1.25x,1.5x;",
		"hCh9H6D7P1O[106:104],> Halo Curve,Minimal,Min+,Mild,Mild+,Moderate,Mod+,Strong-,Strong;",
		"hCh9H6D7P1O[108:107],> Halo Spread,Original,Wide 1,Wide 2,Focus;",
		"hCh9H6D7P1O[111:109],> Halo Compression,Off,2,4,6,8,16,24,32;",
		"hCh9H6D7P1O[112],> Halo Grid,16x16,8x8;",
		"hCh9P1O[93:92],> Inter-Frame Decay,Off,Short,Medium,Long;",
		"hCh9D7P1O[86],> Color Space,Original,WG6100->709;",
		"hCh9D7P1O[85:83],> Color Channels,RGB,RBG,GRB,GBR,BRG,BGR,B/W,Flux;",
		"hCh9D7P1O[88:87],> Slot Mask,Off,Mild,Medium,Max;",
		"P2,Video Geometry;",
		"P2O[77:75],Orientation,Normal,Rotate 90 CW,Rotate 180,Rotate 90 CCW,Mirror H,Mirror V,Mirror H+90CW,Mirror H+90CCW;",
		"P2O[64],Zoom,Normal,Wide;",
		"hDP2-;",
		"h3P2O[59:57],CRT V-Offset,0,+4,+8,+12,-4,-8,-10;",
		"h4P2O[59:57],CRT V-Offset,0,+2,+4,+6,-2,-4,-6;",
		"hDP2O[62:60],CRT H-Offset,0,+1,+2,+3,-1,-2,-3;",
		"-;",
		"P3,System;",
		"P3-;",
		"P3O[5],Pause when OSD is open,Off,On;",
		"P3O[6],Dim video after 60s,On,Off;",
		"P3-;",
		"P3O[10],PCB Audio Filter,On,Off;",
		"P4,Service Menu;",
		"P4-,WARNING: Leave at default!;",
		"P4-,Changes can degrade image;",
		"P4-,quality or exceed CRT specs;",
		"P4-,       See README.md;",
		"P4-;",
		"P4O[119:117],Override,Auto  Next: 240p ,240p  Next: 480i ,480i  Next: 480p ,480p  Next: 720p ,720p  Next: 1080p,1080p Next: Auto ;",
		"dFP4T[116],   Keep Resolution (10s);",
		"h0P4O[56],        120 Hz,Off        ,On         ;",
		"P4-;",
		"P4O[79:78],Aspect Ratio,Auto,Scale 4:3,Stretched,Pixel Perfect;",
		"P4-;",
		"P4O[11],Effects Bypass,Off,On;",
		"P4O[127:126],Buffer Mode,EOF + VBL,VBL,EOF;",
		"P4O[9:8],Beam Velocity,Off,0.125,0.25,0.33;",
		"P4O[123:122],Bloom Exponent,2.50,2.25,2.00,1.50;",
		"DIP;",
		"hE-;",
		"hEP5,Controls;",
		"hEP5-,Cannon/Punch Rotation;",
		"hEP5-;",
		"hEP5O[70:67],Sensitivity,1x,1.25x,1.5x,1.75x,2x,3x,4x,0.0625x,0.125x,0.1875x,0.25x,0.375x,0.5x,0.625x,0.75x,0.875x;",
		"hEP5O[71],Direction,Normal,Reversed;",
		"hEP5O[66:65],Analog Stick,L/R Speed,Directional,Circular,Off;",
		"hEP5-;",
		"hEP5-,Active Controls;",
		"hEP5-,Spinner / Mouse:  always on;",
		"hEP5-,D-Pad Turn:       always on;",
		"hEh8P5-,Left & Right Stick:  Active;",
		"-;",
		"P6,Core Info;",
		"P6-,Cinematronics Color (1981);",
		"P6-;",
		"P6-,Boxing Bugs:;",
		"P6-,  Jack Ritter & Scott Boden;",
		"P6-,War of the Worlds (color):;",
		"P6-,  Tim Skelly & Rob Patton;",
		"P6-;",
		"P6-,Hardware FPGA core & HD CRT;",
		"P6-,vector beam simulation;",
		"P6-,by Videodr0me (2026).;",
		"P6-;",
		"P6-,Drop a quarter in the slot;",
		"P6-,and fuel future FPGA cores:;",
		"P6-;",
		"P6-,buymeacoffee.com/videodr0me;",
		"-;",
		"R7,Reset;",
		"J1,Fire,Glove/Shield,Start 1/Panic,Start 2/Panic,Coin,Pause;",
		"jn,A,B,Start,Select,R,L;",
		"I,Profile: 80s Cruise Control,Profile: 80s Overdrive,Profile: Neon Knockout,Profile: A Bug's Eye,Profile: Custom 1,Profile: Custom 2,Profile: A Touch of CRT,Copied to Custom 1,Copied to Custom 2,Profile: A Martian's Eye,Video override reverted,Video mode: 480i,Video mode: 240p;",
		"V,v0.1.", `BUILD_DATE
	};

	hps_io #(.CONF_STR(CONF_STR)) hps_io_inst (
		.clk_sys            (clk_source),
		.HPS_BUS            (HPS_BUS),
		.joystick_0         (joystick_0),
		.joystick_1         (joystick_1),
		.joystick_l_analog_0(analog_l_0),
		.joystick_l_analog_1(analog_l_1),
		.joystick_r_analog_0(analog_r_0),
		.joystick_r_analog_1(analog_r_1),
		.spinner_0          (spinner_0),
		.spinner_1          (spinner_1),
		.paddle_0           (paddle_0),
		.paddle_1           (paddle_1),
		.ps2_mouse          (ps2_mouse),
		.buttons            (buttons),
		.forced_scandoubler (),
		.direct_video       (direct_video),
		.video_rotated      (1'b0),
		.new_vmode          (video_mode_toggle),
		.gamma_bus          (gamma_bus),
		.status             (main_status),
		.status_in          (status),
		.status_set         (capture_reply),
		.EXT_BUS            (extension_bus),
		.ps2_key            (ps2_key),
		.info_req           (profile_info_req),
		.info               (profile_info),
		.status_menumask    (osd_menu_mask),
		.ioctl_download     (ioctl_download),
		.ioctl_wr           (ioctl_wr),
		.ioctl_addr         (ioctl_addr),
		.ioctl_dout         (ioctl_dout),
		.ioctl_index        (ioctl_index),
		.ioctl_wait         (1'b0)
	);

	pll pll (
		.refclk  (CLK_50M),
		.rst     (1'b0),
		.outclk_0(clk_render),
		.locked  (pll_locked)
	);

	assign joystick = joystick_0 | joystick_1;

	logic  [23:0] paused_rgb;
	logic  [7:0]  raw_video_r;
	logic  [7:0]  raw_video_g;
	logic  [7:0]  raw_video_b;
	logic         machine_reset;
	logic         video_reset;
	(* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS"} *)
	logic  [1:0]  video_mode_restart_src = 2'b00;
	logic         pause_cpu;
	assign        machine_reset = platform_reset_src || status[ST_MAIN_RESET] ||
	                              status[ST_GAME_RESET] || buttons[1] || rom_download ||
	                              !rom_loaded || !pll_ready_src;
	always_ff @(posedge clk_source)
		video_mode_restart_src <= {video_mode_restart_src[0], video_mode_restart};
	assign video_reset = machine_reset || video_mode_restart_src[1];

	wire        pause_dim;
	(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
	logic [1:0] pause_dim_sync = 2'b00;

	always_ff @(posedge clk_render)
		pause_dim_sync <= {pause_dim_sync[0], pause_dim};

	assign paused_rgb = pause_dim_sync[1] ? {raw_video_r >> 1, raw_video_g >> 1, raw_video_b >> 1}
	                                      : {raw_video_r, raw_video_g, raw_video_b};

	pause #(.RW(8), .GW(8), .BW(8), .CLK_HZ(50_000_000)) pause_inst (
		.clk_sys      (clk_source),
		.reset        (machine_reset),
		.user_button  (joystick[9]),
		.pause_request(1'b0),
		.options      ({~status[ST_DIM], status[ST_OSD_PAUSE]}),
		.OSD_STATUS   (OSD_STATUS),
		.r            (8'd0),
		.g            (8'd0),
		.b            (8'd0),
		.pause_cpu    (pause_cpu),
		.dim_video    (pause_dim),
		.rgb_out      ()
	);

	logic signed [15:0] boxing_audio, worlds_audio;
	wire  signed [15:0] machine_audio = boxing ? boxing_audio : worlds_audio;
	logic signed [15:0] x0, y0, x1, y1;
	logic        [11:0] color;
	logic         [4:0] shift;
	logic               draw, dot, frame_done;

	cinecolor_io cabinet (
		.clk             (clk_source),
		.reset           (platform_reset_src),
		.machine_reset   (machine_reset),
		.pause           (pause_cpu),
		.download        (ioctl_download),
		.wr              (ioctl_wr),
		.index           (ioctl_index),
		.addr            (ioctl_addr),
		.data            (ioctl_dout),
		.joy0            (joystick_0),
		.joy1            (joystick_1),
		.analog_l_0      (analog_l_0),
		.analog_r_0      (analog_r_0),
		.analog_l_1      (analog_l_1),
		.analog_r_1      (analog_r_1),
		.spinner_0       (spinner_0),
		.spinner_1       (spinner_1),
		.paddle_0        (paddle_0),
		.paddle_1        (paddle_1),
		.ps2_mouse       (ps2_mouse),
		.stick_mode      (status[STICK_MODE_LSB +: 2]),
		.dial_sensitivity(status[DIAL_SENS_LSB +: 4]),
		.dial_reverse    (status[ST_DIAL_REV]),
		.dial_offset     (dial_offset),
		.mux_select      (sound_latch[7]),
		.spinner_read    (sound_latch[1]),
		.boxing          (boxing),
		.loaded          (rom_loaded),
		.rom_wr          (rom_wr),
		.inputs          (cabinet_inputs),
		.switches        (switches)
	);

	ccpu_color_machine machine (
		.clk        (clk_source),
		.reset      (machine_reset),
		.pause      (pause_cpu),
		.boxing     (boxing),
		.rom_wr     (rom_wr),
		.rom_addr   (ioctl_addr[14:0]),
		.rom_data   (ioctl_dout),
		.inputs     (cabinet_inputs),
		.switches   (switches),
		.sound_latch(sound_latch),
		.color      (color),
		.x0         (x0),
		.y0         (y0),
		.x1         (x1),
		.y1         (y1),
		.shift      (shift),
		.dot        (dot),
		.draw       (draw),
		.dial_offset(dial_offset),
		.frame_done (frame_done)
	);

	audio_80_10875_01 worlds_sound (
		.clk           (clk_source),
		.reset         (machine_reset || boxing),
		.pause         (pause_cpu),
		.wotw          (1'b1),
		.pcb_filter_off(status[ST_AUDIO_FILTER_OFF]),
		.sound_latch   (sound_latch),
		.audio         (worlds_audio)
	);

	audio_81_11516_01 boxing_sound (
		.clk           (clk_source),
		.reset         (machine_reset || !boxing),
		.pause         (pause_cpu),
		.pcb_filter_off(status[ST_AUDIO_FILTER_OFF]),
		.sound_latch   (sound_latch),
		.audio         (boxing_audio)
	);

	logic        sdram_data_oe;
	logic [15:0] sdram_data_out;
	logic  [1:0] sdram_dqm;
	logic        fifo_high_water;

	assign SDRAM_CLK  = ~clk_render;
	assign SDRAM_DQ   = sdram_data_oe ? sdram_data_out : 16'hzzzz;
	assign SDRAM_DQML = sdram_dqm[0];
	assign SDRAM_DQMH = sdram_dqm[1];

	cinecolor_video video (
		.clk_source             (clk_source),
		.clk_render             (clk_render),
		.reset                  (machine_reset),
		.video_reset            (video_reset),
		.init_reset             (!pll_ready_src),
		.allow_hdmi_lock        (main_ready),
		.display_timeout        (display_timeout),
		.display_retry_toggle   (display_retry_toggle),
		.direct_video           (direct_video),
		.hdmi_width             (HDMI_WIDTH),
		.hdmi_height            (HDMI_HEIGHT),
		.mode_120hz             (applied_120hz),
		.video_override         (video_override),
		.crt_vertical_position  (status[CRT_VERTICAL_LSB +: 3]),
		.crt_horizontal_position(status[CRT_HORIZONTAL_LSB +: 3]),
		.aspect_ratio           (status[ASPECT_LSB +: 2]),
		.buffer_mode            (status[BUFFER_MODE_LSB +: 2]),
		.geometry_orientation   (status[ORIENTATION_LSB +: 3]),
		.geometry_zoom_wide     (status[ST_ZOOM_WIDE]),
		.profile_settings       (resolved_settings),
		.effects_bypass         (status[ST_BYPASS]),
		.bloom_exp              (status[BLOOM_EXP_LSB +: 2]),
		.velocity_comp          (status[VELOCITY_LSB +: 2]),
		.boxing                 (boxing),
		.x0                     (x0),
		.y0                     (y0),
		.x1                     (x1),
		.y1                     (y1),
		.color                  (color),
		.shift                  (shift),
		.dot                    (dot),
		.draw                   (draw),
		.frame_done             (frame_done),
		.video_arx              (VIDEO_ARX),
		.video_ary              (VIDEO_ARY),
		.ce_pixel               (CE_PIXEL),
		.video_de               (VGA_DE),
		.video_r                (raw_video_r),
		.video_g                (raw_video_g),
		.video_b                (raw_video_b),
		.hsync                  (VGA_HS),
		.vsync                  (VGA_VS),
		.field                  (video_field),
		.mode_supports_120hz    (video_supports_120hz),
		.profile_resolution     (profile_resolution),
		.auto_resolution        (auto_resolution),
		.auto_height_valid      (auto_height_valid),
		.fifo_high_water        (fifo_high_water),
		.video_mode_toggle      (video_mode_toggle),
		.video_freeze           (video_freeze),
		.mode_restart           (video_mode_restart),
		.ddram_clk              (DDRAM_CLK),
		.ddram_busy             (DDRAM_BUSY),
		.ddram_burst_count      (DDRAM_BURSTCNT),
		.ddram_address          (DDRAM_ADDR),
		.ddram_data_out         (DDRAM_DOUT),
		.ddram_data_ready       (DDRAM_DOUT_READY),
		.ddram_read             (DDRAM_RD),
		.ddram_data_in          (DDRAM_DIN),
		.ddram_byte_enable      (DDRAM_BE),
		.ddram_write            (DDRAM_WE),
		.sdram_data_in          (SDRAM_DQ),
		.sdram_data_out         (sdram_data_out),
		.sdram_data_oe          (sdram_data_oe),
		.sdram_cke              (SDRAM_CKE),
		.sdram_ncs              (SDRAM_nCS),
		.sdram_nras             (SDRAM_nRAS),
		.sdram_ncas             (SDRAM_nCAS),
		.sdram_nwe              (SDRAM_nWE),
		.sdram_dqm              (sdram_dqm),
		.sdram_address          (SDRAM_A),
		.sdram_bank             (SDRAM_BA)
	);

	assign CLK_VIDEO      = clk_render;
	assign VGA_R          = paused_rgb[23:16];
	assign VGA_G          = paused_rgb[15:8];
	assign VGA_B          = paused_rgb[7:0];
	assign VGA_F1         = video_field;
	assign VGA_SL         = 2'b00;
	assign VGA_SCALER     =  1'b0;
	assign VGA_DISABLE    =  1'b0;
	assign HDMI_FREEZE    = video_freeze;
	assign HDMI_BLACKOUT  = 1'b0;
	assign HDMI_BOB_DEINT = 1'b0;

	assign AUDIO_L   = pause_cpu ? 16'sd0 : machine_audio;
	assign AUDIO_R   = AUDIO_L;
	assign AUDIO_S   =  1'b1;
	assign AUDIO_MIX = 2'b00;

	assign LED_USER  = fifo_high_water || ioctl_download;
	assign LED_DISK  = 2'b00;
	assign LED_POWER = 2'b00;
	assign BUTTONS   = 2'b00;

	assign ADC_BUS  = 4'bzzzz;
	assign USER_OUT =   7'h7f;
	assign {UART_RTS, UART_TXD, UART_DTR} = 3'b000;
	assign {SD_SCK, SD_MOSI, SD_CS}       = 3'bzzz;

`ifdef MISTER_FB
	assign FB_EN          =  1'b0;
	assign FB_FORMAT      =  5'd0;
	assign FB_WIDTH       = 12'd0;
	assign FB_HEIGHT      = 12'd0;
	assign FB_BASE        = 32'd0;
	assign FB_STRIDE      = 14'd0;
	assign FB_FORCE_BLANK =  1'b0;
`ifdef MISTER_FB_PALETTE
	assign FB_PAL_CLK     =  1'b0;
	assign FB_PAL_ADDR    =  8'd0;
	assign FB_PAL_DOUT    = 24'd0;
	assign FB_PAL_WR      =  1'b0;
`endif
`endif

`ifdef MISTER_DUAL_SDRAM
	assign SDRAM2_CLK =    1'bz;
	assign SDRAM2_A   = 13'hzzz;
	assign SDRAM2_BA  =   2'bzz;
	assign SDRAM2_DQ  = 16'hzzzz;
	assign {SDRAM2_nCS, SDRAM2_nCAS, SDRAM2_nRAS, SDRAM2_nWE} = 4'hf;
`endif

endmodule
