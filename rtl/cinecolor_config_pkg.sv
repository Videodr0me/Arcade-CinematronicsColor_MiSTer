// ============================================================================
// CineColor status fields, menu masks and per-game CRT profiles.
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
// ============================================================================

`default_nettype none

package cinecolor_config_pkg;
	import vfb_control_pkg::*;

	localparam int ST_MAIN_RESET       =  0;
	localparam int ST_OSD_PAUSE        =  5,
	               ST_DIM              =  6,
	               ST_GAME_RESET       =  7;
	localparam int VELOCITY_LSB        =  8,
	               ST_AUDIO_FILTER_OFF = 10;
	localparam int ST_BYPASS           = 11,
	               PROFILE_LSB         = 12,
	               CUSTOM_INIT_BIT     = 15;
	// Each 33-bit Custom slot includes a reserved bit at offset 14.
	localparam int CUSTOM1_LSB        = 16,
	               CUSTOM2_LSB        = 80;
	localparam int PROFILE_BITS       = $bits(vfb_profile_settings_t);
	localparam int ST_120HZ           =  56;
	localparam int CRT_VERTICAL_LSB   =  57,
	               CRT_HORIZONTAL_LSB =  60;
	localparam int ST_ZOOM_WIDE       =  64;
	localparam int STICK_MODE_LSB     =  65,
	               DIAL_SENS_LSB      =  67,
	               ST_DIAL_REV        =  71;
	localparam int ORIENTATION_LSB    =  75,
	               ASPECT_LSB         =  78;
	localparam int ST_VIDEO_KEEP      = 116,
	               VIDEO_OVERRIDE_LSB = 117;
	localparam int BLOOM_EXP_LSB      = 122,
	               BUFFER_MODE_LSB    = 126;

	localparam int MASK_SUPPORTS_120HZ   =  0;
	localparam int MASK_ACTIVE_480       =  3;
	localparam int MASK_CRT_240          =  4;
	localparam int MASK_BLOOM_OFF        =  5;
	localparam int MASK_HALO_OFF         =  6;
	localparam int MASK_BYPASS           =  7;
	localparam int MASK_STICK_ENABLED    =  8;
	localparam int MASK_PROFILE_LSB      =  9;
	localparam int MASK_CUSTOM           = 12;
	localparam int MASK_ACTIVE_SD        = 13;
	localparam int MASK_BOXINGB          = 14;
	localparam int MASK_OVERRIDE_PENDING = 15;

	localparam logic [1:0] GAME_WOTW    = 2'd0;
	localparam logic [1:0] GAME_BOXINGB = 2'd1;
	// Game ID reserved for Cosmic Chasm.
	localparam logic [1:0] GAME_CCHASM = 2'd2;

	localparam logic [1:0] RES_240P  = 2'd0;
	localparam logic [1:0] RES_480P  = 2'd1;
	localparam logic [1:0] RES_720P  = 2'd2;
	localparam logic [1:0] RES_1080P = 2'd3;

	// Encodings 6 and 7 are reserved and treated as VIDEO_OVR_AUTO.
	localparam logic [2:0] VIDEO_OVR_AUTO  = 3'd0;
	localparam logic [2:0] VIDEO_OVR_240P  = 3'd1;
	localparam logic [2:0] VIDEO_OVR_480I  = 3'd2;
	localparam logic [2:0] VIDEO_OVR_480P  = 3'd3;
	localparam logic [2:0] VIDEO_OVR_720P  = 3'd4;
	localparam logic [2:0] VIDEO_OVR_1080P = 3'd5;

	localparam logic [2:0] PROFILE_TOUCH       = 3'd6;
	localparam logic [2:0] PROFILE_TYPICAL     = 3'd0;
	localparam logic [2:0] PROFILE_OVERDRIVEN  = 3'd1;
	localparam logic [2:0] PROFILE_NEON        = 3'd2;
	localparam logic [2:0] PROFILE_SIGNATURE   = 3'd3;
	localparam logic [2:0] PROFILE_BUGS_EYE    = PROFILE_SIGNATURE;
	localparam logic [2:0] PROFILE_MARTIAN_EYE = PROFILE_SIGNATURE;
	localparam logic [2:0] PROFILE_CUSTOM1     = 3'd4;
	localparam logic [2:0] PROFILE_CUSTOM2     = 3'd5;

	localparam vfb_profile_settings_t DEFAULT_PROFILE = '{
		dot_mode:    DOT_1X,    brightness:  BRIGHTNESS_11,
		bloom_width: BLOOM_OFF, bloom_curve: CURVE_MINIMAL,
		halo_filter: HALO_OFF,  halo_curve:  CURVE_MINIMAL,
		halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_16, halo_grid: HALO_GRID_16,
		inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
		presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
	};

	// Keep a complete set of presets for each game, even when settings match.
	// This lets us tune each game independently in future updates.
	// =========================================================================
	//  BOXING BUGS  --  Fixed CRT Profiles (240p / 480p / 720p / 1080p)
	// =========================================================================

	function automatic vfb_profile_settings_t boxingb_240p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:      boxingb_240p = '{
				dot_mode:    DOT_15X,    brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_MILD,
				halo_filter: HALO_OFF,   halo_curve:  CURVE_MILD_P,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:    boxingb_240p = '{
				dot_mode:    DOT_15X,    brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_033X,  halo_curve:  CURVE_MILD_P,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_24, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN: boxingb_240p = '{
				dot_mode:    DOT_25X,     brightness:  BRIGHTNESS_13,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_MILD_P,
				halo_filter: HALO_050X,   halo_curve:  CURVE_MILD_P,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_24, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_SHORT, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_NEON:       boxingb_240p = '{
				dot_mode:    DOT_25X,     brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_32, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_BUGS_EYE:   boxingb_240p = '{
				dot_mode:    DOT_25X,     brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_32, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:            boxingb_240p = DEFAULT_PROFILE;
		endcase
	endfunction

	function automatic vfb_profile_settings_t boxingb_480p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:      boxingb_480p = '{
				dot_mode:    DOT_2X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_075X,  halo_curve:  CURVE_MINIMAL,
				halo_spread: SPREAD_WIDE2, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:    boxingb_480p = '{
				dot_mode:    DOT_2X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_STRONG_M,
				halo_filter: HALO_125X,  halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_8, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_SHORT, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN: boxingb_480p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_WIDE2, halo_knee: KNEE_8, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_NEON:       boxingb_480p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_14,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_BUGS_EYE:   boxingb_480p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_14,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:            boxingb_480p = DEFAULT_PROFILE;
		endcase
	endfunction

	function automatic vfb_profile_settings_t boxingb_720p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:      boxingb_720p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_100X,   halo_curve:  CURVE_MINIMAL,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_8, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:    boxingb_720p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG_M,
				halo_filter: HALO_125X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_8, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN: boxingb_720p = '{
				dot_mode:    DOT_3X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_150X,  halo_curve:  CURVE_MILD,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_2, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_NEON:       boxingb_720p = '{
				dot_mode:    DOT_4X,     brightness:  BRIGHTNESS_13,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,  halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_24, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_BUGS_EYE:   boxingb_720p = '{
				dot_mode:    DOT_4X,     brightness:  BRIGHTNESS_13,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,  halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_24, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:            boxingb_720p = DEFAULT_PROFILE;
		endcase
	endfunction

	function automatic vfb_profile_settings_t boxingb_1080p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:      boxingb_1080p = '{
				dot_mode:    DOT_4X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_100X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_2, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:    boxingb_1080p = '{
				dot_mode:    DOT_4X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_150X,  halo_curve:  CURVE_MILD,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_6, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN: boxingb_1080p = '{
				dot_mode:    DOT_5X,       brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_NORMAL, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_125X,    halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_WIDE2, halo_knee: KNEE_2, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_NEON:       boxingb_1080p = '{
				dot_mode:    DOT_5X,      brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_BROAD, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MOD_PLUS,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_4, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_BUGS_EYE:   boxingb_1080p = '{
				dot_mode:    DOT_5X,      brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_BROAD, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MOD_PLUS,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_4, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:            boxingb_1080p = DEFAULT_PROFILE;
		endcase
	endfunction

	// =========================================================================
	//  WAR OF THE WORLDS (COLOR)  --  Fixed CRT Profiles (240p / 480p / 720p / 1080p)
	// =========================================================================

	function automatic vfb_profile_settings_t wotw_240p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:       wotw_240p = '{
				dot_mode:    DOT_15X,    brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_MILD,
				halo_filter: HALO_OFF,   halo_curve:  CURVE_MILD_P,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:     wotw_240p = '{
				dot_mode:    DOT_15X,    brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_033X,  halo_curve:  CURVE_MILD_P,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_24, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN:  wotw_240p = '{
				dot_mode:    DOT_25X,     brightness:  BRIGHTNESS_13,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_MILD_P,
				halo_filter: HALO_050X,   halo_curve:  CURVE_MILD_P,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_24, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_SHORT, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_NEON:        wotw_240p = '{
				dot_mode:    DOT_25X,     brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_32, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_MARTIAN_EYE: wotw_240p = '{
				dot_mode:    DOT_25X,     brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_32, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:             wotw_240p = DEFAULT_PROFILE;
		endcase
	endfunction

	function automatic vfb_profile_settings_t wotw_480p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:       wotw_480p = '{
				dot_mode:    DOT_2X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_075X,  halo_curve:  CURVE_MINIMAL,
				halo_spread: SPREAD_WIDE2, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_OFF, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:     wotw_480p = '{
				dot_mode:    DOT_2X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_THIN, bloom_curve: CURVE_STRONG_M,
				halo_filter: HALO_125X,  halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_8, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_SHORT, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN:  wotw_480p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_WIDE2, halo_knee: KNEE_8, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_NEON:        wotw_480p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_14,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_MARTIAN_EYE: wotw_480p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_14,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_16, halo_grid: HALO_GRID_8,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:             wotw_480p = DEFAULT_PROFILE;
		endcase
	endfunction

	function automatic vfb_profile_settings_t wotw_720p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:       wotw_720p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_100X,   halo_curve:  CURVE_MINIMAL,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_8, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:     wotw_720p = '{
				dot_mode:    DOT_3X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG_M,
				halo_filter: HALO_100X,   halo_curve:  CURVE_MILD,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_2, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN:  wotw_720p = '{
				dot_mode:    DOT_3X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_125X,  halo_curve:  CURVE_MILD,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_8, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_NEON:        wotw_720p = '{
				dot_mode:    DOT_4X,     brightness:  BRIGHTNESS_13,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,  halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_24, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_MARTIAN_EYE: wotw_720p = '{
				dot_mode:    DOT_4X,     brightness:  BRIGHTNESS_13,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_150X,  halo_curve:  CURVE_MODERATE,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_24, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:             wotw_720p = DEFAULT_PROFILE;
		endcase
	endfunction

	function automatic vfb_profile_settings_t wotw_1080p(input logic [2:0] profile_i);
		case (profile_i)
			PROFILE_TOUCH:       wotw_1080p = '{
				dot_mode:    DOT_4X,      brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_TIGHT, bloom_curve: CURVE_STRONG,
				halo_filter: HALO_100X,   halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_FOCUS, halo_knee: KNEE_2, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_MEDIUM, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_TYPICAL:     wotw_1080p = '{
				dot_mode:    DOT_4X,     brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_SOFT, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_125X,  halo_curve:  CURVE_MIN_PLUS,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_24, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_OVERDRIVEN:  wotw_1080p = '{
				dot_mode:    DOT_5X,       brightness:  BRIGHTNESS_12,
				bloom_width: BLOOM_NORMAL, bloom_curve: CURVE_MOD_PLUS,
				halo_filter: HALO_125X,    halo_curve:  CURVE_MILD,
				halo_spread: SPREAD_ORIGINAL, halo_knee: KNEE_24, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_WG6100_709,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_MILD, reserved: 1'b0
			};
			PROFILE_NEON:        wotw_1080p = '{
				dot_mode:    DOT_5X,      brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_BROAD, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MOD_PLUS,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_4, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_ORIGINAL, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			PROFILE_MARTIAN_EYE: wotw_1080p = '{
				dot_mode:    DOT_5X,      brightness:  BRIGHTNESS_15,
				bloom_width: BLOOM_BROAD, bloom_curve: CURVE_MODERATE,
				halo_filter: HALO_150X,   halo_curve:  CURVE_MOD_PLUS,
				halo_spread: SPREAD_WIDE1, halo_knee: KNEE_4, halo_grid: HALO_GRID_16,
				inter_frame_decay: INTER_LONG, color_space: COLORSPACE_OFF,
				presentation_color: CHANNEL_FLUX, slot_mask: SLOT_MASK_OFF, reserved: 1'b0
			};
			default:             wotw_1080p = DEFAULT_PROFILE;
		endcase
	endfunction

	// =========================================================================
	//  Preset Dispatcher
	// =========================================================================

	function automatic vfb_profile_settings_t fixed_profile(
		input logic [1:0] game,
		input logic [2:0] profile,
		input logic [1:0] resolution
	);
		case (game)
			GAME_BOXINGB: begin
				case (resolution)
					RES_240P: fixed_profile = boxingb_240p(profile);
					RES_480P: fixed_profile = boxingb_480p(profile);
					RES_720P: fixed_profile = boxingb_720p(profile);
					default:  fixed_profile = boxingb_1080p(profile);
				endcase
			end
			default:      begin
				case (resolution)
					RES_240P: fixed_profile = wotw_240p(profile);
					RES_480P: fixed_profile = wotw_480p(profile);
					RES_720P: fixed_profile = wotw_720p(profile);
					default:  fixed_profile = wotw_1080p(profile);
				endcase
			end
		endcase
	endfunction
endpackage

`default_nettype wire
