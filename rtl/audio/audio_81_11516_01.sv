// ============================================================================
// Boxing Bugs discrete sound board 81-11516-01, based on schematic 72-11516-00 (A-21 to A-26).
// Copyright (C) 2026 Videodr0me
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Each LM566 uses its own RC network. Schematic 72-11516-00 gives U52 (dying bug)
// and U53 (egg cracking) different timing components, a distinction MAME's default
// netlist does not model. The PCB filter includes U70, which MAME does not emulate.
//
// U43, U33 and U44 divide 5 MHz by 11, 2 and 2 for a 113,636.36 Hz music clock.
// Pitches measured in an original cabinet recording imply 113,606 Hz.
// MAME's default HLE clock is inaccurate. Its 277,778 Hz input to U44 yields
// 138,889 Hz, raising pitch by 22.22%.
//
// U53 clocks U22 continuously. The egg command releases counter clear and
// disconnects the R62 pull-down so C24 charges during the falling sweep.
// Pause holds the sound board state and mutes both channels at the top level.
// ============================================================================

`default_nettype none

module audio_81_11516_01 (
	input  wire                clk, reset, pause, pcb_filter_off,
	input  wire          [7:0] sound_latch,
	output logic signed [15:0] audio
);
	// Machine reset clears sound_latch and pins_q on the same clock. The first rising
	// edge after reset therefore comes from a write to the sound latch.
	logic  [7:0] pins_q,      effects;
	logic [15:0] serial_word, music_word;
	wire         shift_clock   = sound_latch[4] && !pins_q[4];
	wire         effects_clock = sound_latch[1] && !pins_q[1];
	wire         music_clock   = sound_latch[0] && !pins_q[0];
	wire  [10:0] gate          = {~sound_latch[3], ~sound_latch[2], ~music_word[14],
	                              ~effects[0], ~effects[1], effects[2], effects[3],
	                              ~effects[4], ~effects[5], ~effects[6], ~effects[7]};

	always_ff @(posedge clk) begin
		if (reset) begin
			pins_q      <=     8'd0;
			serial_word <=    16'd0;
			effects     <=    8'hf3;
			music_word  <= 16'h7000;
		end else if (!pause) begin
			pins_q <= sound_latch;
			if (shift_clock)   serial_word <= {sound_latch[7], serial_word[15:1]};
			if (effects_clock) effects     <= serial_word[15:8];
			if (music_clock)   music_word  <= serial_word;
		end
	end

	// 20 MHz / 4 / 11 / 2 / 2. U43 reloads 0101, giving 440 clocks at 50 MHz.
	logic  [8:0] music_div;
	logic [11:0] note_count;
	logic        note;
	always_ff @(posedge clk) begin
		if (reset) begin
			music_div  <=  9'd0;
			note_count <= 12'd0;
			note       <=  1'b0;
		end else if (!pause) begin
			music_div <= music_div == 439 ? 9'd0 : music_div + 1'd1;
			if (music_clock && !music_word[15]) note_count <= serial_word[11:0];
			else if (music_div == 439 && music_word[15]) begin
				if (&note_count) begin
					note_count <= music_word[11:0];
					note       <= !note;
				end else note_count <= note_count + 1'd1;
			end
		end
	end

	logic  [9:0] fx_div;
	logic  [5:0] bell_div, random_div;
	logic [11:0] fx_counter;
	logic  [3:0] push_a, push_b, random_ones;
	logic  [7:0] chirp_noise;
	always_ff @(posedge clk) begin
		if (reset) begin
			fx_div      <= 10'd0;
			bell_div    <=  6'd0;
			fx_counter  <= 12'd0;
			push_a      <=  4'd0;
			push_b      <=  4'd0;
			random_div  <=  6'd0;
			chirp_noise <=  8'd0;
			random_ones <=  4'd0;
		end else if (!pause) begin
			fx_div <= fx_div == 639 ? 10'd0 : fx_div + 1'd1;
			if (!gate[4]) push_a <= 4'd0;
			if (!gate[5]) push_b <= 4'd0;
			if (fx_div == 639) begin
				fx_counter <= fx_counter + 1'd1;
				bell_div   <= bell_div == 45 ? 6'd0 : bell_div + 1'd1;
				if (bell_div == 45) begin
					if (gate[4]) push_a <= push_a + 1'd1;
					if (gate[5]) push_b <= push_b + 1'd1;
					random_div <= random_div + 1'd1;
					if (&random_div) begin
						random_ones <= chirp_noise[7] ? random_ones + 1'd1 : 4'd0;
						chirp_noise <= &random_ones ?
						               8'd0 :
						               {chirp_noise[6:0], ~^{chirp_noise[7], chirp_noise[3:1]}};
					end
				end
			end
		end
	end

	// 192 kHz integration at a 50 MHz input clock, with no accumulated rate error.
	logic [13:0] sample_count;
	logic        sample_en_q;
	wire         sample_en = sample_count >= 12452;
	always_ff @(posedge clk) begin
		if (reset) sample_count <= 14'd0;
		else if (!pause)
			sample_count <= sample_en ? sample_count - 14'd12452 : sample_count + 14'd48;
	end

	// Control voltages are Q24 volts. Order: chirp, crack, dying, beetle, bounce, cannon.
	// Vhigh = 15 * (51k || 1M) / 51k (cannon calibrated to cabinet shots).
	// Vlow includes a 270k pull-down (bounce: 330k). RC alpha = 1-exp(-1/(192000*Rth*C)).
	// Bounce uses C36 + C37 (2.3 uF). The cannon uses a calibrated C43 discharge
	// coefficient of 4369 in Q24, compared with 4519 from the nominal parts.
	localparam integer CV_HIGH [0:5] = '{239446470, 239446470, 239446470,
	                                     239446470, 239446470, 236554447};
	localparam integer CV_LOW  [0:5] = '{202968381, 202968381, 202968381,
	                                     202968381, 208750520, 202968381};
	localparam integer RC_ON   [0:5] = '{966, 3124, 966, 452, 898, 4369};
	localparam integer RC_OFF  [0:5] = '{818, 2648, 818, 383, 783, 3831};
	// LM566 f = k * (15 - Vc) / (Rtiming * Ctiming * 15). Slopes are Q24 cycles/sample/volt.
	// C16=1n, C26=2.2n, C20=1n, C33=10n, C40=470n, C75=10n.
	// The nominal k is 2.4. U53 uses k = 2.58029 for the egg sweep.
	// Beetle and cannon slopes follow board and cabinet measurements.
	localparam integer VCO_SLOPE [0:5] = '{873813, 1102000, 1271001,
	                                       127846, 4375, 147535};
	integer            cv [0:5];
	logic   [23:0]     phase [0:5];
	logic              chirp_half, dying_half;
	logic   [1:0]      chirp_count, beetle_count, cannon_count;
	logic   [3:0]      crack_count, dying_count;
	logic   [14:0]     beetle_time;
	logic              beetle_level, bounce_clock_q;

	// Signal arithmetic is Q16 volts at the summing amplifier output.
	localparam integer HP_ALPHA  [0:5] = '{7234428, 79862, 40521, 40002, 152119, 2912};
	localparam integer ENV_DECAY [0:3] = '{775, 248, 324, 505};
	// Bell levels, OTA gain and shaping coefficients are model choices.
	// The carrier amplitudes are Q16 volts. The gain and both filter coefficients are Q24.
	localparam logic signed [31:0] BELL_LP_ALPHA_Q24 =  32'sd3000000;
	localparam logic signed [31:0] BELL_OTA_GAIN_Q24 = 32'sd52000000;
	localparam logic signed [31:0] BELL_HP_ALPHA_Q24 =   32'sd480000;
	localparam logic signed [31:0] BELL_MAIN_Q16     =   32'sd118000;
	localparam logic signed [31:0] BELL_SECOND_Q16   =    32'sd40000;

	localparam logic signed [31:0] AMP_RF_Q24       = 32'sd5716994;
	localparam logic signed [31:0] AMP_COUPLING_Q24 =    32'sd8565;
	localparam logic signed [31:0] AMP_FEEDBACK_Q24 =  32'sd470003;

	// Model U61 turn-off with an extra decrement during bell decay.
	// Above BELL_KNEE_T (-30.5 dB) subtract BELL_KNEE_FIXED.
	// At or below it subtract (env[3] >>> 14) + 1.
	localparam integer BELL_KNEE_T     = 500000;
	localparam integer BELL_KNEE_FIXED =     28;

	integer            coupling [0:5], env [0:3], music_env [0:1];
	integer            music_raw;
	integer            bell_dc, bell_lp, bell_hp, cs_dc, filtered;
	integer            pcb_rf, pcb_hp_dc, pcb_lp, pcb_out;
	integer            noise_dc, noise_first, noise_second;
	logic   [16:0]     noise_lfsr;
	logic   [1:0]      noise_div;

	// Single-port M10K CA3080 tanh ROM shared between U64 (noise) and U61 (bell).
	// Q16 output; input includes the divider scaling and 26 mV thermal voltage.
	(* romstyle = "M10K" *) logic signed [31:0] ota_curve [0:255];
	logic   signed [31:0] ota_q, ota_sample, ota_bell;
	integer               noise_index, bell_index;
	logic          [7:0]  ota_addr;
	initial $readmemh("rtl/audio/audio_81_11516_01_ota.hex", ota_curve);
	always_comb begin
		noise_index = (noise_second >>> 11) + 128;
		if (noise_index < 0)   noise_index =   0;
		if (noise_index > 255) noise_index = 255;

		// U61 drives the shared curve at twice the U64 scale. Bell peaks
		// beyond the table range hold the nearest endpoint.
		bell_index = (bell_lp >>> 10) + 128;
		if (bell_index < 0)   bell_index =   0;
		if (bell_index > 255) bell_index = 255;

		// Select the noise address on sample_en and the following clock.
		// Capture the noise result on sample_en_q and the bell result
		// at stage 20 when calc_phase is 1.
		ota_addr = (sample_en || sample_en_q) ? noise_index[7:0] : bell_index[7:0];
	end
	always_ff @(posedge clk) ota_q <= ota_curve[ota_addr];

	// Each sample requires 46 operations on one signed multiplier, three clocks per operation.
	// The 138 clocks fit within the shortest 260-clock interval. Pause holds the sample.
	logic          [10:0] gate_q;
	logic          [5:0]  cv_pull_q;
	logic          [1:0]  music_off_q;
	logic                 chirp_reset_q, dying_reset_q;
	integer               direct [0:5], bell_sample, bounce_sample;
	integer               noise_drive, bounce_step;
	integer               cs, mixed, partial, noise_first_next;
	logic          [5:0]  stage;
	logic          [1:0]  calc_phase;
	logic                 busy;
	logic   signed [31:0] mul_a, mul_b, mul_a_q, mul_b_q;
	logic   signed [63:0] product;
	wire    signed [31:0] result         = $signed(product[55:24]);
	wire    signed [31:0] result_dc      = result != 32'sd0 ?
	                                       result :
	                                       (mul_a_q > 32'sd0 ?
	                                            32'sd1 :
	                                            (mul_a_q < 32'sd0 ? -32'sd1 : 32'sd0));
	wire    signed [31:0] out_q16        = pcb_filter_off ? filtered : pcb_out;
	wire    signed [31:0] bell_knee      = env[3] > BELL_KNEE_T ? BELL_KNEE_FIXED
	                                                            : ((env[3] >>> 14) + 32'sd1);
	wire           [2:0]  vco_index      = stage[3:1];
	wire           [2:0]  coupling_index = 3'(stage - 6'd12);
	wire           [1:0]  env_index      = 2'(stage - 6'd32);
	wire           [3:0]  env_gate       = {gate_q[10], gate_q[9], gate_q[1:0]};

	always_comb begin
		mul_a = 32'sd0;
		mul_b = 32'sd0;
		if (stage < 12) begin
			mul_a = stage[0] ?
			        (cv_pull_q[vco_index] ? CV_LOW[vco_index] : CV_HIGH[vco_index]) -
			        cv[vco_index] :
			        251658240 - cv[vco_index];
			mul_b = stage[0] ? (cv_pull_q[vco_index] ? RC_ON[vco_index] : RC_OFF[vco_index])
			                 : VCO_SLOPE[vco_index];
		end else if (stage < 18) begin
			mul_a = direct[coupling_index] - coupling[coupling_index];
			mul_b = HP_ALPHA[coupling_index];
		end else begin
			case (stage)
				// C11/C12 and R16/R17: 7.52 ms coupling poles and soft LP before U61 OTA.
				18: begin mul_a = bell_sample - bell_dc;             mul_b = 11616; end
				19: begin mul_a = (bell_sample - bell_dc) - bell_lp; mul_b = BELL_LP_ALPHA_Q24; end
				20: begin mul_a = ota_sample;                        mul_b = 73148826; end
				21: begin mul_a = partial;                           mul_b = env[0]; end
				22: begin mul_a = ota_sample;                        mul_b = 234076242; end
				23: begin mul_a = partial;                           mul_b = env[1]; end
				24: begin mul_a = bounce_sample;                     mul_b = env[2]; end
				25: begin mul_a = ota_bell;                          mul_b = BELL_OTA_GAIN_Q24; end
				// Post-U61 high-pass removes the 212 Hz product while keeping 1698 Hz dominant.
				26: begin mul_a = partial - bell_hp;                 mul_b = BELL_HP_ALPHA_Q24; end
				27: begin mul_a = partial - bell_hp;                 mul_b = env[3]; end
				// Music square into U67, effectively DC coupled (C71 with R184 = 510k).
				28: begin mul_a = music_raw;        mul_b = music_env[0]; end
				29: begin mul_a = music_raw;        mul_b = music_env[1]; end
				30: begin mul_a = cs - cs_dc;       mul_b = 32261;        end
				31: begin mul_a = mixed - filtered; mul_b = 9156424;      end
				32, 33, 34, 35:
					begin
						mul_a = env[env_index];
						mul_b = ENV_DECAY[env_index];
					end
				36: begin
					// AS0: 51k/36k/0.1u.
					mul_a = (music_off_q[0] ? 0 : 16777216) - music_env[0];
					mul_b = music_off_q[0] ? 24255 : 41358;
				end
				37: begin
					// AS1: 24k/100k/0.22u (Q24 target ~24576/35062 * 2^24).
					mul_a = (music_off_q[1] ? 0 : 11759496) - music_env[1];
					mul_b = music_off_q[1] ? 3971 : 20508;
				end
				38: begin mul_a = noise_drive - noise_dc - noise_first; mul_b = 128502; end
				39: begin mul_a = noise_first - noise_second;           mul_b = 48545;  end
				40: begin mul_a = noise_first - noise_second;           mul_b = 485452; end
				41: begin mul_a = noise_second;                         mul_b = 184388; end
				42: begin mul_a = noise_drive - noise_dc;               mul_b = 874;    end
				// U70 on A-24 uses the RF, coupling and feedback RC poles in stages 43 through 45.
				// Each Q24 pole is round(2^24 * (1 - exp(-1 / (192000*R*C)))).
				43:      begin
					mul_a = mixed - pcb_rf;
					mul_b = AMP_RF_Q24;
				end
				44:      begin
					mul_a = (pcb_rf <<< 8) - pcb_hp_dc;
					mul_b = AMP_COUPLING_Q24;
				end
				45:      begin
					mul_a = (pcb_rf - (pcb_hp_dc >>> 8)) - pcb_lp;
					mul_b = AMP_FEEDBACK_Q24;
				end
				default: begin end
			endcase
		end
	end

	always_ff @(posedge clk) begin
		if (reset) begin
			for (int k = 0; k < 6; k++) begin
				cv[k]       <= (k == 1 || k == 2 || k == 4) ? CV_LOW[k] : CV_HIGH[k];
				phase[k]    <= 24'd0;
				coupling[k] <=     0;
				direct[k]   <=     0;
			end
			for (int k = 0; k < 4; k++) env[k] <= 0;
			for (int k = 0; k < 2; k++) music_env[k] <= 0;
			chirp_half       <=      1'b0;
			dying_half       <=      1'b0;
			chirp_count      <=      2'd0;
			crack_count      <=      4'd0;
			dying_count      <=      4'd0;
			beetle_count     <=      2'd0;
			cannon_count     <=      2'd0;
			beetle_time      <=     15'd0;
			beetle_level     <=      1'b0;
			bounce_clock_q   <=      1'b0;
			gate_q           <=     11'd0;
			cv_pull_q        <=      6'd0;
			music_off_q      <=      2'd0;
			chirp_reset_q    <=      1'b0;
			dying_reset_q    <=      1'b0;
			sample_en_q      <=      1'b0;
			ota_sample       <=    32'sd0;
			ota_bell         <=    32'sd0;
			noise_lfsr       <= 17'h1ffff;
			noise_div        <=      2'd0;
			noise_drive      <=         0;
			noise_dc         <=         0;
			noise_first      <=         0;
			noise_second     <=         0;
			noise_first_next <=         0;
			music_raw        <=         0;
			bell_sample      <=         0;
			bounce_sample    <=         0;
			bounce_step      <=         0;
			bell_dc          <=         0;
			bell_lp          <=         0;
			bell_hp          <=         0;
			cs               <=         0;
			cs_dc            <=         0;
			mixed            <=         0;
			filtered         <=         0;
			pcb_rf           <=         0;
			pcb_hp_dc        <=         0;
			pcb_lp           <=         0;
			pcb_out          <=         0;
			partial          <=         0;
			audio            <=    16'sd0;
			stage            <=      6'd0;
			calc_phase       <=      2'd0;
			busy             <=      1'b0;
			mul_a_q          <=    32'sd0;
			mul_b_q          <=    32'sd0;
			product          <=    64'sd0;
		end else if (!pause) begin
			sample_en_q <= sample_en;
			if (sample_en_q) ota_sample <= ota_q;

			if (sample_en) begin
				gate_q        <= gate;
				cv_pull_q     <= {gate[8], !gate[9], beetle_level, !gate[6],
				                  !gate[3], chirp_noise[7]};
				music_off_q   <= music_word[13:12];
				chirp_reset_q <= chirp_noise[7];
				dying_reset_q <= fx_counter[10];
				direct[0]     <= chirp_count[1] ? 273067 : -273067;
				// U22 QD, QC and QB through R68-R70, with the direct channels' 5 V scale.
				direct[1]     <= (crack_count[3] ? 24983 : 0) +
				                 (crack_count[2] ? 14093 : 0) +
				                 (crack_count[1] ? 11694 : 0);
				direct[2]     <= (dying_count[3] ? 11703 : -11703) +
				                 (dying_count[2] ? 11703 : -11703) +
				                 (dying_count[1] ? 11703 : -11703);
				direct[3]     <= beetle_count[1] ? 13653 : -13653;
				direct[4]     <= cannon_count[1] ? 52097 : -52097;
				direct[5]     <= (push_a[2] ? 10923 : -10923) + (push_b[3] ? 10923 : -10923);
				bounce_sample <= phase[4][23] ? 13206 : -13206;
				music_raw     <= note ? 35062 : -35062;
				// U34 supplies 1698.37 Hz (main carrier);
				// U26 supplies 2441.41 Hz (softer upper carrier).
				bell_sample <= (bell_div < 6'd21 ? BELL_MAIN_Q16 : -BELL_MAIN_Q16) +
				               (fx_counter[4:0] < 5'd15 ? BELL_SECOND_Q16 : -BELL_SECOND_Q16);
				// U58 inverts the 52.4288 ms clock. C37 shares charge with C36.
				bounce_step    <= fx_counter[11] != bounce_clock_q ?
				                  (fx_counter[11] ? -3647221 : 3647221) :
				                  0;
				bounce_clock_q <= fx_counter[11];
				// U19: 129.6 ms cabinet-calibrated period, preserving the 2k/910k duty ratio.
				if (!gate[7]) begin
					beetle_time  <= 15'd0;
					beetle_level <=  1'b0;
				end else if (beetle_time == 0) begin
					beetle_level <= !beetle_level;
					beetle_time  <= beetle_level ? 15'd12429 : 15'd12455;
				end else beetle_time <= beetle_time - 1'd1;
				noise_drive          <= noise_lfsr[0] ? 491520 : -491520;
				noise_div            <= noise_div + 1'd1;
				if (&noise_div) noise_lfsr <= {noise_lfsr[0] ^ noise_lfsr[3], noise_lfsr[16:1]};
				// 4096 PCM counts/volt, with one integration interval of output delay.
				audio      <= out_q16 > 32'sd524272 ? 16'sh7fff :
				              out_q16 < -32'sd524288 ? 16'sh8000 : 16'(out_q16 >>> 4);
				stage      <= 6'd0;
				calc_phase <= 2'd0;
				busy       <= 1'b1;
				mixed      <=    0;
			end else if (busy) begin
				calc_phase <= calc_phase == 2 ? 2'd0 : calc_phase + 1'd1;
				if (calc_phase == 0) begin
					mul_a_q <= mul_a;
					mul_b_q <= mul_b;
				end
				if (calc_phase == 1) begin
					product <= mul_a_q * mul_b_q;
					if (stage == 20) ota_bell <= ota_q;
				end
				if (calc_phase == 2) begin
					stage <= stage + 1'd1;
					if (stage < 12) begin
						if (stage[0]) cv[vco_index] <= cv[vco_index] + result +
						                             (vco_index == 4 ? bounce_step : 0);
						else begin
							logic [24:0] phase_next;
							phase_next = {1'b0, phase[vco_index]} + result[24:0];
							phase[vco_index] <= phase_next[23:0];
							case (vco_index)
								0:       begin
									if (chirp_reset_q) chirp_half <= 1'b0;
									else if (phase_next[24]) chirp_half <= !chirp_half;
									if (!gate_q[2]) chirp_count <= 2'd0;
									else if ((phase_next[24] || chirp_reset_q) && chirp_half)
										chirp_count <= chirp_count + 1'd1;
								end
								1:       begin
									if (!gate_q[3]) crack_count <= 4'd0;
									else if (phase_next[24]) crack_count <= crack_count + 1'd1;
								end
								2:       begin
									if (dying_reset_q) dying_half <= 1'b0;
									else if (phase_next[24]) dying_half <= !dying_half;
									if (!gate_q[6]) dying_count <= 4'd0;
									else if ((phase_next[24] || dying_reset_q) && dying_half)
										dying_count <= dying_count + 1'd1;
								end
								3:       begin
									if (!gate_q[7]) beetle_count <= 2'd0;
									else if (phase_next[24]) beetle_count <= beetle_count + 1'd1;
								end
								5:       begin
									if (!gate_q[8]) cannon_count <= 2'd0;
									else if (phase_next[24]) cannon_count <= cannon_count + 1'd1;
								end
								default: begin end
							endcase
						end
					end else if (stage < 18) begin
						coupling[coupling_index] <= coupling[coupling_index] + result;
						mixed                    <= mixed + direct[coupling_index] -
						                            coupling[coupling_index];
					end else begin
						case (stage)
							20, 22, 25, 38, 40: partial <= result;
							18:                 bell_dc <= bell_dc + result;
							19:                 bell_lp <= bell_lp + result;
							21:                 cs      <= result;
							26:                 bell_hp <= bell_hp + result;
							23, 24, 27, 28, 29: cs      <= cs + result;
							30:                 begin
								cs_dc <= cs_dc + result;
								mixed <= mixed + cs - cs_dc;
							end
							31:                 filtered <= filtered + result;
							32, 33, 34, 35:     begin
								// Q2/Q3 charge C13 in about 80 us;
								// U61 decays with V_BE turn-off knee.
								if (env_gate[env_index])
									env[env_index] <= env_index == 3 && env[3] < 15684949 ?
									                  env[3] + 1092267 :
									                  16777216;
								else if (env_index == 2'd3)
									env[3] <= env[3] > result + bell_knee ?
									          env[3] - result - bell_knee :
									          32'sd0;
								else
									env[env_index] <= env[env_index] > 0 ?
									                  env[env_index] - result - 1 :
									                  0;
							end
							36:                 music_env[0] <= music_env[0] + result;
							37:                 music_env[1] <= music_env[1] + result;
							// Coupled RC ladder: both nodes use the preceding sample's voltages.
							// A-24: R130=6.8k, R131=18k, C49=0.1u, C50=0.01u, load R132+R133.
							39:      noise_first_next <= noise_first + partial - result;
							41:      begin
								noise_second <= noise_second + partial - result;
								noise_first  <= noise_first_next;
							end
							42:      noise_dc  <= noise_dc + result;
							43:      pcb_rf    <= pcb_rf + result;
							44:      pcb_hp_dc <= pcb_hp_dc + result_dc;
							45:      begin
								pcb_lp <= pcb_lp + result;
								// C55 opens the R151 leg at DC, leaving U70 at unity gain.
								// Midband gain is 1 + R155/R151 = 27. The direct path from
								// pcb_rf approximates the normalized 1/27 shelf with 1/32.
								pcb_out <= (pcb_lp + result) + ((pcb_rf - (pcb_lp + result)) >>> 5);
								busy    <= 1'b0;
							end
							default: begin end
						endcase
					end
				end
			end
		end
	end
endmodule

`default_nettype wire
