// ============================================================================
// Cinematronics discrete audio 38-10861-01 / PCB 80-10875-01 (War of the Worlds / Star Castle)
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// IC9 and IC17 follow the LM566 circuits on schematic 72-10861-02, sheets 1 and 2.
// PCB Audio Filter selects the IC25 output stage, which MAME does not emulate.
// Both settings retain Q17/Q18 crossover distortion on the drone.
// Output scale is 4096 counts/volt.
// We checked the 3.393 Hz beat at maximum pitch against original cabinet recordings
// and measured about 3.4 Hz in both. Beat depth and harmonics differ.
// The source board for the Star Castle laser sample (pfire.wav) is unknown.
// ============================================================================

`default_nettype none

module audio_80_10875_01 (
	input  wire                clk,
	input  wire                reset,
	input  wire                pause,
	input  wire                wotw,
	input  wire                pcb_filter_off,
	input  wire          [7:0] sound_latch,
	output logic signed [15:0] audio
);
	localparam integer              CLK_HZ      = 50_000_000;
	localparam integer              PHASE_BITS  = $clog2(CLK_HZ);
	localparam logic [PHASE_BITS:0] PHASE_LIMIT = (PHASE_BITS+1)'(CLK_HZ);

	localparam logic signed [31:0] AMP_RF_Q24       = 32'sd5716994;
	localparam logic signed [31:0] AMP_COUPLING_Q24 =    32'sd8565;
	localparam logic signed [31:0] AMP_FEEDBACK_Q24 =  32'sd470003;

	// Schematic 72-10861-02 sheet 1: IC9 LM566 background VCO control voltage
	// V_CC - V_5 = -V(IC9.5) in Q28 volts (1 V = 2^28 = 268,435,456).
	// Derived from D5=10V (1N5240B), 7406/R3..R8 binary ladder into IC7 (R9=820 Ohm),
	// IC8 inverting LPF (R10=R11=3.3M, C11=0.68uF, R12=5.1M/-15V, R13=1.6M/GND), and
	// level shifter R14=2k, R15=18k, R17=10k/GND, R18=91k/-15V -> 1.02053..3.24894 V.
	localparam integer BG_DV_TARGET [0:7] = '{
		32'sd273946444, 32'sd359401451, 32'sd444856458, 32'sd530311466,
		32'sd615766473, 32'sd701221481, 32'sd786676488, 32'sd872131495
	};

	// Schematic 72-10861-02 sheet 2: IC17 LM566 laser VCO control voltage
	// V_CC - V_5 = 15V - V(C22) in Q28 volts (R39=51k/+15V, R41=270k via Q4,
	// R42=1M/GND, C22=0.68uF): 2.90214 V idle (tau=27.97 ms) to 0.72788 V active (tau=33.00 ms).
	localparam integer LASER_DV_MAX = 32'sd779037749;
	localparam integer LASER_DV_MIN = 32'sd195388320;

	// LM566 model f = k*(Vcc - Vc)/(R*C*Vs). The effective fitted
	// coefficient is 2.779. The nominal data-sheet coefficient is 2.4.
	//   IC9  background (sheet 1, R16=10k,  C13=2.2nF, Vs=15V): 8422 Hz/V ->  8,594..27,362 Hz.
	//   IC17 laser      (sheet 2, R43=4.3k, C24=4.7nF, Vs=15V): 9167 Hz/V -> 26,603.. 6,672 Hz.
	localparam integer      BG_VCO_SLOPE    = 8422;
	localparam integer      LASER_VCO_SLOPE = 9167;
	localparam integer      BG_HZ_INIT_I    = ((BG_DV_TARGET[0] >>> 12) * BG_VCO_SLOPE) >>> 16;
	localparam integer      LASER_HZ_INIT_I = ((LASER_DV_MAX >>> 12) * LASER_VCO_SLOPE) >>> 16;
	localparam logic [15:0] BG_HZ_INIT      = BG_HZ_INIT_I[15:0];
	localparam logic [15:0] LASER_HZ_INIT   = LASER_HZ_INIT_I[15:0];

	// IC2 (74LS164) serial shift register and IC3 (74LS377) control latch,
	// schematic 72-10861-02 sheet 1. War of the Worlds rewires the latch
	// outputs and inverts star enable.
	logic [7:0] sound_q, serial_shift, control;
	wire  [7:0] serial_control = wotw ?
	                             {serial_shift[2], serial_shift[2], serial_shift[2],
	                              serial_shift[0], serial_shift[7], !serial_shift[6],
	                              serial_shift[3], serial_shift[4]} :
	                             serial_shift;
	wire        shift_edge     = sound_latch[4] && !sound_q[4];
	wire        latch_edge     = sound_latch[0] && !sound_q[0];

	// Exact 192 kHz integration at 50 MHz (48 / 12500), with no rate drift.
	logic [13:0] sample_count;
	wire         sample_en = sample_count >= 14'd12452;

	// 50 MHz VCO phase accumulators for background (/126, /128) and laser dividers.
	logic [PHASE_BITS-1:0] bg_phase, laser_phase;
	logic           [15:0] bg_hz,    laser_hz;
	wire    [PHASE_BITS:0] bg_sum    = {1'b0, bg_phase} + {{(PHASE_BITS+1-16){1'b0}}, bg_hz};
	wire    [PHASE_BITS:0] laser_sum = {1'b0, laser_phase} + {{(PHASE_BITS+1-16){1'b0}}, laser_hz};
	wire                   bg_ce     = bg_sum >= PHASE_LIMIT;
	wire                   laser_ce  = laser_sum >= PHASE_LIMIT;

	logic [5:0] bg_count;
	logic       bg_div126;
	logic [6:0] bg_div128;
	logic [3:0] laser_divider;

	// S2688 / MM5837 17-bit LFSR clocked at 48 kHz (every fourth 192 kHz sample).
	logic [16:0] noise_lfsr;
	logic  [1:0] noise_div;
	wire         noise_bit = !noise_lfsr[0];

	// IC16 555 squarewave: nominal 55.06 Hz (R32=2k, R33=130k, C20=0.1uF).
	logic [11:0] sq_cnt;
	logic        square_bit;

	// IC23 555 star modulator (sheet 2): cabinet-calibrated 9.65 Hz astable.
	logic [13:0] star_ic23_cnt;
	logic        star_ic23_hi;

	// Shared CA3080 tanh LUT: 1024 entries x signed 16-bit Q15, 0.0625 mV/step.
	logic signed [15:0] ota_tanh [0:1023];
	logic         [9:0] ota_addr;
	logic signed [15:0] ota_val;
	initial $readmemh("rtl/audio/audio_80_10875_01_ota.hex", ota_tanh);

	function automatic [9:0] clamp_lut(input integer idx);
		begin
			if (idx < 0)         clamp_lut = 10'd0;
			else if (idx > 1023) clamp_lut = 10'd1023;
			else                 clamp_lut = idx[9:0];
		end
	endfunction

	// 4096 PCM16 counts/volt (+/-8.0 V full scale, matching Boxing Bugs gain).
	function automatic signed [15:0] sat_q16_to_pcm16(input integer v_q16);
		begin
			if (v_q16 > 32'sd524272)       sat_q16_to_pcm16 = 16'sh7fff;
			else if (v_q16 < -32'sd524288) sat_q16_to_pcm16 = 16'sh8000;
			else                           sat_q16_to_pcm16 = 16'(v_q16 >>> 4);
		end
	endfunction

	integer noise_drive, noise_dc, noise_ac;
	integer soft_n1,     soft_n2,  soft_n1_next;
	integer loud_n1,     loud_n2,  loud_n1_next;
	integer thr_n1,      thr_n2,   thr_n1_next;

	integer env [0:3];
	integer bg_cv, laser_cv;
	integer star_v39, star_v40, star_v39_next;
	logic   star_ic24_hi;

	logic [9:0] ota_idx [0:4];
	integer     bg_u_q24,  bg_op,        bg_spk_q24;
	integer     bg_sample, laser_sample, star_sample;
	integer     bg_dc,   laser_dc, star_dc,    ota_dc;
	integer     ota_sum, mixed,    preamp_lpf, partial;

	// IC25/Q17/Q18 final amplifier states (C47*Rpot 12.7 kHz, C43*R121 15.6 Hz, C44*R120 868.3 Hz).
	integer pcb_rf, pcb_hp_dc, pcb_lp, pcb_out;
	// Stage 47 models crossover on the drone before mixing, so both taps include it.
	// pcb_filter_off = 1 (OSD Off) selects preamp_lpf; 0 (OSD On) selects pcb_out (stages 44-46).
	wire signed [31:0] out_q16 = pcb_filter_off ? preamp_lpf : pcb_out;

	logic       soft_q, loud_q, laser_q, fire_q, shield_q, thrust_q, star_en_q;
	logic       sq_q, star_ic23_q;
	logic [2:0] dac_q;

	// Each sample requires 48 operations on one signed 32x32 multiplier at 3 clocks each
	// (144 clocks total, within the 260-clock minimum 192 kHz sample interval).
	logic         [5:0] stage;
	logic         [1:0] calc_phase;
	logic               busy;
	logic signed [31:0] mul_a, mul_b, mul_a_q, mul_b_q;
	logic signed [63:0] product;
	wire  signed [31:0] result     = $signed(product[55:24]);
	wire  signed [31:0] result_q15 = $signed(product[46:15]);
	wire  signed [31:0] result_dc  = result != 32'sd0 ?
	                                 result :
	                                 (mul_a_q > 32'sd0 ? 32'sd1
	                                                   : (mul_a_q < 32'sd0 ? -32'sd1 : 32'sd0));

	wire signed [31:0] star_v40_new = star_v40 + partial + result;

	// IC25 drives the unbiased Q17/Q18 pair. The drone model retains 1/32 of the drive
	// through the Class-B crossover region to approximate the residual path through R123.
	wire signed [31:0] bg_op_raw = bg_op - (bg_op >>> 9) + result;
	wire signed [31:0] bg_op_lim = bg_op_raw > 32'sd24576000 ? 32'sd24576000 :
	                               bg_op_raw < -32'sd24576000 ? -32'sd24576000 : bg_op_raw;
	wire signed [31:0] bg_sub    = bg_op_lim >>> 5;
	wire signed [31:0] bg_spk_nx = bg_op_lim > 32'sd6144000 ? (bg_op_lim - 32'sd6144000) + bg_sub :
	                               bg_op_lim < -32'sd6144000 ? (bg_op_lim + 32'sd6144000) + bg_sub :
	                                   bg_sub;

	always_comb begin
		mul_a = 32'sd0;
		mul_b = 32'sd0;
		case (stage)
			// Noise DC blocking (C18=0.1u, R28=1M: 100 ms).
			0: begin mul_a = noise_drive - noise_dc; mul_b = 32'sd874; end
			// Soft Explosion coupled noise ladder:
			// R58=18k/C28=0.22u, R59=15k/C29=0.1u, R60+R61=7.93k.
			1: begin mul_a = noise_ac - soft_n1; mul_b = 32'sd22066;  end
			2: begin mul_a = soft_n1 - soft_n2;  mul_b = 32'sd26479;  end
			3: begin mul_a = soft_n1 - soft_n2;  mul_b = 32'sd58254;  end
			4: begin mul_a = soft_n2;            mul_b = 32'sd110191; end
			// Loud Explosion coupled noise ladder:
			// R69=6.8k/C31=0.1u, R70=18k/C32=0.01u, R71+R72=47.39k.
			5: begin mul_a = noise_ac - loud_n1; mul_b = 32'sd128502; end
			6: begin mul_a = loud_n1 - loud_n2;  mul_b = 32'sd48545;  end
			7: begin mul_a = loud_n1 - loud_n2;  mul_b = 32'sd485452; end
			8: begin mul_a = loud_n2;            mul_b = 32'sd184388; end
			// Thrust coupled noise ladder (R107=8.2k/C35=0.22u, R108=47k/C36=0.33u, R109+R110=23k).
			9:  begin mul_a = noise_ac - thr_n1; mul_b = 32'sd48438; end
			10: begin mul_a = thr_n1 - thr_n2;   mul_b = 32'sd8451;  end
			11: begin mul_a = thr_n1 - thr_n2;   mul_b = 32'sd5634;  end
			12: begin mul_a = thr_n2;            mul_b = 32'sd11513; end
			// Envelopes: Soft (0.5/220 ms), Loud (0.5/470 ms), Fire (0.5/136 ms),
			// Thrust (59.4/118.8 ms).
			13: begin
				mul_a = (!soft_q ? 32'sd16777216 : 32'sd0) - env[0];
				mul_b = !soft_q ? 32'sd173856 : 32'sd397;
			end
			14: begin
				mul_a = (!loud_q ? 32'sd16777216 : 32'sd0) - env[1];
				mul_b = !loud_q ? 32'sd173856 : 32'sd186;
			end
			15: begin
				mul_a = (!fire_q ? 32'sd16777216 : 32'sd0) - env[2];
				mul_b = !fire_q ? 32'sd173856 : 32'sd642;
			end
			16: begin
				mul_a = (!thrust_q ? 32'sd16777216 : 32'sd0) - env[3];
				mul_b = !thrust_q ? 32'sd1471 : 32'sd736;
			end
			// IC9 Background LM566 (sheet 1): C11*R11 (2.244 s) Q28-volt RC,
			// then f = dV * BG_VCO_SLOPE.
			17: begin mul_a = BG_DV_TARGET[dac_q] - bg_cv; mul_b = 32'sd39;      end
			18: begin mul_a = bg_cv >>> 4;                 mul_b = BG_VCO_SLOPE; end
			// IC17 Laser LM566 (sheet 2): C22 (33.0/28.0 ms) Q28-volt RC,
			// then f = dV * LASER_VCO_SLOPE.
			19: begin
				mul_a = (!laser_q ? LASER_DV_MIN : LASER_DV_MAX) - laser_cv;
				mul_b = !laser_q ? 32'sd2648 : 32'sd3124;
			end
			20: begin mul_a = laser_cv >>> 4; mul_b = LASER_VCO_SLOPE; end
			// Star coupled C39/C40 (IC23.3 = 0.1..4.4 V,
			// NE555 IC24 discharge sat 0.15 V -> ~1030 Hz).
			21: begin
				mul_a = (star_ic23_q ? 32'sd73819750 : 32'sd1677722) - star_v39;
				mul_b = 32'sd3295;
			end
			22: begin mul_a = star_v40 - star_v39; mul_b = 32'sd2734;  end
			23: begin mul_a = star_v39 - star_v40; mul_b = 32'sd17877; end
			24: begin
				mul_a = (star_ic24_hi ? 32'sd83886080 : 32'sd2516582) - star_v40;
				mul_b = star_ic24_hi ? 32'sd93356 : 32'sd215437;
			end
			// OTA input voltage scaling to 0.0625 mV/step LUT offsets.
			25: begin mul_a = soft_n2;  mul_b = 32'sd222103; end
			26: begin mul_a = loud_n2;  mul_b = 32'sd33708;  end
			27: begin mul_a = noise_ac; mul_b = 32'sd1707;   end
			28: begin mul_a = thr_n2;   mul_b = 32'sd178087; end
			29: begin mul_a = noise_ac; mul_b = 32'sd1707;   end
			// CA3080 OTA outputs: tanh(V_in / 51.72 mV) * V_sat * env (Q16 volts at IC27.6).
			30: begin mul_a = {{16{ota_val[15]}}, ota_val}; mul_b = 32'sd787228;  end
			31: begin mul_a = partial;                      mul_b = env[0];       end
			32: begin mul_a = {{16{ota_val[15]}}, ota_val}; mul_b = 32'sd787228;  end
			33: begin mul_a = partial;                      mul_b = env[1];       end
			34: begin mul_a = {{16{ota_val[15]}}, ota_val}; mul_b = 32'sd557056;  end
			35: begin mul_a = partial;                      mul_b = env[2];       end
			36: begin mul_a = {{16{ota_val[15]}}, ota_val}; mul_b = 32'sd1283862; end
			37: begin mul_a = partial;                      mul_b = env[3];       end
			38: begin mul_a = {{16{ota_val[15]}}, ota_val}; mul_b = 32'sd720896;  end
			// AC coupling poles into IC27 summing junction (DC states in Q24 volts).
			39: begin mul_a = (bg_sample    <<< 8) - bg_dc;    mul_b = 32'sd13696; end
			40: begin mul_a = (laser_sample <<< 8) - laser_dc; mul_b = 32'sd67500; end
			41: begin mul_a = (star_sample  <<< 8) - star_dc;  mul_b = 32'sd1066;  end
			42: begin mul_a = (ota_sum      <<< 8) - ota_dc;   mul_b = 32'sd32261; end
			// IC27 pin 6 drives J1-8. The preamp model uses a 24.1 kHz low-pass filter.
			43: begin mul_a = mixed - preamp_lpf;              mul_b = 32'sd9152835; end
			// IC25/Q17/Q18 on sheet 2: RF, coupling and feedback poles in stages 44..46.
			// Each Q24 pole is round(2^24 * (1 - exp(-1 / (192000*R*C)))).
			44: begin mul_a = mixed - pcb_rf;                        mul_b = AMP_RF_Q24;       end
			45: begin mul_a = (pcb_rf <<< 8) - pcb_hp_dc;            mul_b = AMP_COUPLING_Q24; end
			46: begin mul_a = (pcb_rf - (pcb_hp_dc >>> 8)) - pcb_lp; mul_b = AMP_FEEDBACK_Q24; end
			// The drone model uses a 680 us ramp to approximate IC25 recovery at crossover.
			47:      begin mul_a = bg_u_q24 - bg_spk_q24;            mul_b = 32'sd128502;  end
			default: begin end
		endcase
	end

	always_ff @(posedge clk) begin
		if (!reset && !pause) ota_val <= ota_tanh[ota_addr];
	end

	always_ff @(posedge clk) begin
		if (reset) begin
			sound_q       <= sound_latch;
			serial_shift  <= wotw ? 8'hd9 : 8'h1b;
			control       <= 8'h1b;
			sample_count  <= 14'd0;
			bg_phase      <=    '0;
			laser_phase   <=    '0;
			bg_hz         <= BG_HZ_INIT;
			laser_hz      <= LASER_HZ_INIT;
			bg_count      <=      6'd0;
			bg_div126     <=      1'b0;
			bg_div128     <=      7'd0;
			laser_divider <=      4'd0;
			noise_lfsr    <= 17'h1ffff;
			noise_div     <=      2'd0;
			sq_cnt        <=     12'd0;
			square_bit    <=      1'b0;
			star_ic23_cnt <=     14'd0;
			star_ic23_hi  <=      1'b1;
			noise_drive   <=         0;
			noise_dc      <=         0;
			noise_ac      <=         0;
			soft_n1       <=         0;
			soft_n2       <=         0;
			soft_n1_next  <=         0;
			loud_n1       <=         0;
			loud_n2       <=         0;
			loud_n1_next  <=         0;
			thr_n1        <=         0;
			thr_n2        <=         0;
			thr_n1_next   <=         0;
			for (int k = 0; k < 4; k++) env[k] <= 0;
			bg_cv         <= BG_DV_TARGET[0];
			laser_cv      <= LASER_DV_MAX;
			star_v39      <=    0;
			star_v40      <=    0;
			star_v39_next <=    0;
			star_ic24_hi  <= 1'b1;
			for (int k = 0; k < 5; k++) ota_idx[k] <= 10'd512;
			ota_addr     <=      10'd512;
			bg_u_q24     <=            0;
			bg_op        <=            0;
			bg_spk_q24   <=            0;
			bg_sample    <=            0;
			laser_sample <=         8800;
			star_sample  <=            0;
			bg_dc        <=            0;
			laser_dc     <= 32'sd2252800;
			star_dc      <=            0;
			ota_dc       <=            0;
			ota_sum      <=            0;
			mixed        <=            0;
			preamp_lpf   <=            0;
			pcb_rf       <=            0;
			pcb_hp_dc    <=            0;
			pcb_lp       <=            0;
			pcb_out      <=            0;
			partial      <=            0;
			soft_q       <=         1'b1;
			loud_q       <=         1'b1;
			laser_q      <=         1'b1;
			fire_q       <=         1'b1;
			shield_q     <=         1'b1;
			thrust_q     <=         1'b1;
			star_en_q    <=         1'b0;
			sq_q         <=         1'b0;
			star_ic23_q  <=         1'b1;
			dac_q        <=         3'd0;
			stage        <=         6'd0;
			calc_phase   <=         2'd0;
			busy         <=         1'b0;
			mul_a_q      <=       32'sd0;
			mul_b_q      <=       32'sd0;
			product      <=       64'sd0;
			audio        <=       16'sd0;
		end else if (!pause) begin
			sound_q <= sound_latch;
			if (shift_edge) serial_shift <= {serial_shift[6:0], sound_latch[7]};
			if (latch_edge) control      <= serial_control;

			sample_count <= sample_en ? sample_count - 14'd12452 : sample_count + 14'd48;

			bg_phase     <= PHASE_BITS'(bg_ce    ? bg_sum    - PHASE_LIMIT : bg_sum);
			laser_phase  <= PHASE_BITS'(laser_ce ? laser_sum - PHASE_LIMIT : laser_sum);

			if (control[4]) begin
				bg_count  <= 6'd0;
				bg_div126 <= 1'b0;
				bg_div128 <= 7'd0;
			end else if (bg_ce) begin
				bg_div128 <= bg_div128 + 1'b1;
				if (bg_count == 6'd62) begin
					bg_count  <= 6'd0;
					bg_div126 <= !bg_div126;
				end else bg_count <= bg_count + 1'b1;
			end

			if (sound_latch[3]) laser_divider <= 4'd0;
			else if (laser_ce)  laser_divider <= laser_divider + 1'b1;

			if (sample_en) begin
				soft_q      <= sound_latch[2];
				loud_q      <= sound_latch[1];
				laser_q     <= sound_latch[3];
				fire_q      <= control[0];
				shield_q    <= control[1];
				star_en_q   <= control[2];
				thrust_q    <= control[3];
				dac_q       <= {control[5], control[6], control[7]};
				sq_q        <= square_bit;
				star_ic23_q <= star_ic23_hi;

				// IC15.6 = +/-6.0 V (12 Vp-p -> Q16 = +/-393216) clocked at 48 kHz.
				noise_drive <= noise_bit ? 32'sd393216 : -32'sd393216;
				noise_ac    <= noise_drive - noise_dc;
				noise_div   <= noise_div + 2'd1;
				if (&noise_div) noise_lfsr <= {noise_lfsr[0] ^ noise_lfsr[3], noise_lfsr[16:1]};

				// Direct summing-junction paths in Q16 volts at IC27.6.
				if (control[4]) begin
					bg_u_q24  <= 0;
					bg_sample <= 0;
				end else begin
					case ({bg_div126, bg_div128[6]})
						2'b11:   bg_u_q24 <= 32'sd12288000;
						2'b00:   bg_u_q24 <= -32'sd12288000;
						default: bg_u_q24 <= 32'sd0;
					endcase
					bg_sample <= bg_spk_q24 >>> 8;
				end
				laser_sample <= sound_latch[3] ?
				                8800 :
				                (laser_divider[0] ? 4436 : 0) +
				                (laser_divider[1] ? 9326 : 0) +
				                (laser_divider[3] ? 18186 : 0);
				star_sample  <= control[2] ? (star_ic24_hi ? 7033 : 0) : 0;

				// IC16 555 squarewave: 55.06 Hz (1757 high / 1730 low at 192 kHz).
				if (square_bit && sq_cnt >= 12'd1756) begin
					sq_cnt     <= 12'd0;
					square_bit <=  1'b0;
				end else if (!square_bit && sq_cnt >= 12'd1729) begin
					sq_cnt     <= 12'd0;
					square_bit <=  1'b1;
				end else sq_cnt <= sq_cnt + 12'd1;

				// IC23 555 star modulator: 9.65 Hz (10247 high / 9650 low at 192 kHz).
				if (!control[2]) begin
					star_ic23_cnt <= 14'd0;
					star_ic23_hi  <=  1'b1;
				end else if (star_ic23_hi && star_ic23_cnt >= 14'd10246) begin
					star_ic23_cnt <= 14'd0;
					star_ic23_hi  <=  1'b0;
				end else if (!star_ic23_hi && star_ic23_cnt >= 14'd9649) begin
					star_ic23_cnt <= 14'd0;
					star_ic23_hi  <=  1'b1;
				end else star_ic23_cnt <= star_ic23_cnt + 14'd1;

				audio      <= sat_q16_to_pcm16(out_q16);
				stage      <= 6'd0;
				calc_phase <= 2'd0;
				busy       <= 1'b1;
				ota_sum    <=    0;
				mixed      <=    0;
			end else if (busy) begin
				calc_phase <= calc_phase == 2'd2 ? 2'd0 : calc_phase + 2'd1;
				if (calc_phase == 2'd0) begin
					mul_a_q <= mul_a;
					mul_b_q <= mul_b;
					case (stage)
						29:      ota_addr <= ota_idx[0];
						31:      ota_addr <= ota_idx[1];
						33:      ota_addr <= ota_idx[2];
						35:      ota_addr <= ota_idx[3];
						37:      ota_addr <= ota_idx[4];
						default: begin end
					endcase
				end else if (calc_phase == 2'd1) begin
					product <= mul_a_q * mul_b_q;
				end else begin
					stage <= stage + 6'd1;
					case (stage)
						0: noise_dc <= noise_dc + result;
						1, 3, 5, 7, 9, 11, 21, 23:
							partial <= result;
						2:       soft_n1_next <= soft_n1 + partial - result;
						4:       begin
							soft_n2 <= soft_n2 + partial - result;
							soft_n1 <= soft_n1_next;
						end
						6:       loud_n1_next <= loud_n1 + partial - result;
						8:       begin
							loud_n2 <= loud_n2 + partial - result;
							loud_n1 <= loud_n1_next;
						end
						10:      thr_n1_next <= thr_n1 + partial - result;
						12:      begin
							thr_n2 <= thr_n2 + partial - result;
							thr_n1 <= thr_n1_next;
						end
						13:      begin
							if (!soft_q) env[0] <= env[0] + result;
							else         env[0] <= env[0] + result > 0 ? env[0] + result - 1 : 0;
						end
						14:      begin
							if (!loud_q) env[1] <= env[1] + result;
							else         env[1] <= env[1] + result > 0 ? env[1] + result - 1 : 0;
						end
						15:      begin
							if (!fire_q) env[2] <= env[2] + result;
							else         env[2] <= env[2] + result > 0 ? env[2] + result - 1 : 0;
						end
						16:      begin
							if (!thrust_q) env[3] <= env[3] + result;
							else           env[3] <= env[3] + result > 0 ? env[3] + result - 1 : 0;
						end
						17:      bg_cv         <= bg_cv + result_dc;
						18:      bg_hz         <= result[15:0];
						19:      laser_cv      <= laser_cv + result_dc;
						20:      laser_hz      <= result[15:0];
						22:      star_v39_next <= star_v39 + partial + result;
						24:      begin
							if (!star_en_q) begin
								star_v39     <=    0;
								star_v40     <=    0;
								star_ic24_hi <= 1'b1;
							end else begin
								star_v39 <= star_v39_next;
								star_v40 <= star_v40_new;
								if (star_v40_new >= 32'sd55924053) star_ic24_hi <= 1'b0;
								if (star_v40_new <= 32'sd27962027) star_ic24_hi <= 1'b1;
							end
						end
						25:      ota_idx[0]                      <= clamp_lut(512 + result);
						26:      ota_idx[1]                      <= clamp_lut(512 + result);
						27:      ota_idx[2]                      <= clamp_lut(512 + result +
						                                                      (sq_q ? 50 : -50));
						28:      ota_idx[3]                      <= clamp_lut(512 + result);
						29:      ota_idx[4]                      <= clamp_lut(512 + result);
						30:      partial                         <= result_q15;
						31:      ota_sum                         <= result;
						32:      partial                         <= result_q15;
						33:      ota_sum                         <= ota_sum + result;
						34:      partial                         <= result_q15;
						35:      ota_sum                         <= ota_sum + result;
						36:      partial                         <= result_q15;
						37:      ota_sum                         <= ota_sum + result;
						38:      if (!shield_q && !sq_q) ota_sum <= ota_sum + result_q15;
						39:      begin
							bg_dc <= bg_dc + result_dc;
							mixed <= bg_sample - (bg_dc >>> 8);
						end
						40:      begin
							laser_dc <= laser_dc + result_dc;
							mixed    <= mixed + laser_sample - (laser_dc >>> 8);
						end
						41:      begin
							star_dc <= star_dc + result_dc;
							mixed   <= mixed + star_sample - (star_dc >>> 8);
						end
						42:      begin
							ota_dc <= ota_dc + result_dc;
							mixed  <= mixed + ota_sum - (ota_dc >>> 8);
						end
						43:      preamp_lpf <= preamp_lpf + result;
						44:      pcb_rf     <= pcb_rf + result;
						45:      pcb_hp_dc  <= pcb_hp_dc + result_dc;
						46:      begin
							pcb_lp <= pcb_lp + result;
							// C43 opens the R121 leg at DC, leaving IC25 at unity gain.
							// Midband gain is 1 + R120/R121 = 27. The direct path from
							// pcb_rf approximates the normalized 1/27 shelf with 1/32.
							pcb_out <= (pcb_lp + result) + ((pcb_rf - (pcb_lp + result)) >>> 5);
						end
						47:      begin
							if (control[4]) begin
								bg_op      <= 0;
								bg_spk_q24 <= 0;
							end else begin
								bg_op      <= bg_op_lim;
								bg_spk_q24 <= bg_spk_nx;
							end
							busy <= 1'b0;
						end
						default: begin end
					endcase
				end
			end
		end
	end
endmodule

`default_nettype wire
