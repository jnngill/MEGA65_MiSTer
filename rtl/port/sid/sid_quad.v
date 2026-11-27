// ----------------------------------------------------------------------------
// MEGA65 MiSTer port: four SID chips sharing one filter and one cutoff table.
//
// Derived from sid_top.v of rampa069/verilog-mos-sid (dual SID). The voices
// (sid_voice, sid_envelope, sid_dac) and the cutoff curves (sid_cutoff) are
// used unchanged from that repository; the filter is sid_filter_n, a copy of
// sid_filter with the state queue generalised to CHIPS chips.
//
// The filter is time-shared: 8 clocks per chip after every ce_1m pulse, so
// 4 chips need 32 clocks per SID cycle (40.5 MHz / ~1 MHz gives ~40).
// ----------------------------------------------------------------------------

module sid_quad
#(
	parameter MULTI_FILTERS = 1
)
(
	input         reset,

	input         clk,
	input         ce_1m,

	input   [3:0] cs,
	input         we,
	input         loopback, // MEGA65: read back the write-only registers
	input   [4:0] addr,
	input   [7:0] data_in,
	output  [7:0] data_out,

	input  [12:0] fc_offset,
	input   [7:0] pot_x0, pot_y0, pot_x1, pot_y1, pot_x2, pot_y2, pot_x3, pot_y3,

	output [17:0] audio0,
	output [17:0] audio1,
	output [17:0] audio2,
	output [17:0] audio3,

	input   [3:0] mode,     // per chip: 0 = 6581, 1 = 8580
	input   [1:0] cfg,      // 6581 cutoff curve bank (shared)

	input         ld_clk,   // runtime load of 6581 cutoff curves
	input  [11:0] ld_addr,
	input  [15:0] ld_data,
	input         ld_wr
);

localparam N = 4;

reg  [15:0] Voice_1_Freq[N];
reg  [11:0] Voice_1_Pw[N];
reg   [7:0] Voice_1_Control[N];
reg   [7:0] Voice_1_Att_dec[N];
reg   [7:0] Voice_1_Sus_Rel[N];

reg  [15:0] Voice_2_Freq[N];
reg  [11:0] Voice_2_Pw[N];
reg   [7:0] Voice_2_Control[N];
reg   [7:0] Voice_2_Att_dec[N];
reg   [7:0] Voice_2_Sus_Rel[N];

reg  [15:0] Voice_3_Freq[N];
reg  [11:0] Voice_3_Pw[N];
reg   [7:0] Voice_3_Control[N];
reg   [7:0] Voice_3_Att_dec[N];
reg   [7:0] Voice_3_Sus_Rel[N];

reg  [10:0] Filter_Fc[N];
reg   [7:0] Filter_Res_Filt[N];
reg   [7:0] Filter_Mode_Vol[N];

wire  [7:0] Misc_Osc3[N];
wire  [7:0] Misc_Env3[N];

wire [21:0] voice_1[N];
wire [21:0] voice_2[N];
wire [21:0] voice_3[N];

wire        voice_1_PA_MSB[N];
wire        voice_2_PA_MSB[N];
wire        voice_3_PA_MSB[N];

reg  [17:0] audio[N];
reg   [7:0] bus_data[N];

wire  [7:0] pot_x[N] = '{pot_x0, pot_x1, pot_x2, pot_x3};
wire  [7:0] pot_y[N] = '{pot_y0, pot_y1, pot_y2, pot_y3};

generate
	genvar i;
	for(i=0; i<N; i=i+1) begin :chip

		sid_voice v1
		(
			.clock(clk),
			.ce_1m(ce_1m),
			.reset(reset),
			.mode(mode[i]),
			.freq(Voice_1_Freq[i]),
			.pw(Voice_1_Pw[i]),
			.control(Voice_1_Control[i]),
			.att_dec(Voice_1_Att_dec[i]),
			.sus_rel(Voice_1_Sus_Rel[i]),
			.osc_msb_in(voice_3_PA_MSB[i]),
			.osc_msb_out(voice_1_PA_MSB[i]),
			.voice_out(voice_1[i])
		);

		sid_voice v2
		(
			.clock(clk),
			.ce_1m(ce_1m),
			.reset(reset),
			.mode(mode[i]),
			.freq(Voice_2_Freq[i]),
			.pw(Voice_2_Pw[i]),
			.control(Voice_2_Control[i]),
			.att_dec(Voice_2_Att_dec[i]),
			.sus_rel(Voice_2_Sus_Rel[i]),
			.osc_msb_in(voice_1_PA_MSB[i]),
			.osc_msb_out(voice_2_PA_MSB[i]),
			.voice_out(voice_2[i])
		);

		sid_voice v3
		(
			.clock(clk),
			.ce_1m(ce_1m),
			.reset(reset),
			.mode(mode[i]),
			.freq(Voice_3_Freq[i]),
			.pw(Voice_3_Pw[i]),
			.control(Voice_3_Control[i]),
			.att_dec(Voice_3_Att_dec[i]),
			.sus_rel(Voice_3_Sus_Rel[i]),
			.osc_msb_in(voice_2_PA_MSB[i]),
			.osc_msb_out(voice_3_PA_MSB[i]),
			.voice_out(voice_3[i]),
			.osc_out(Misc_Osc3[i]),
			.env_out(Misc_Env3[i])
		);

		always @(posedge clk) begin
			if (reset) begin
				Voice_1_Freq[i]    <= 0;
				Voice_1_Pw[i]      <= 0;
				Voice_1_Control[i] <= 0;
				Voice_1_Att_dec[i] <= 0;
				Voice_1_Sus_Rel[i] <= 0;
				Voice_2_Freq[i]    <= 0;
				Voice_2_Pw[i]      <= 0;
				Voice_2_Control[i] <= 0;
				Voice_2_Att_dec[i] <= 0;
				Voice_2_Sus_Rel[i] <= 0;
				Voice_3_Freq[i]    <= 0;
				Voice_3_Pw[i]      <= 0;
				Voice_3_Control[i] <= 0;
				Voice_3_Att_dec[i] <= 0;
				Voice_3_Sus_Rel[i] <= 0;
				Filter_Fc[i]       <= 0;
				Filter_Res_Filt[i] <= 0;
				Filter_Mode_Vol[i] <= 0;
			end
			else if(cs[i]) begin
				if (we) begin
					bus_data[i] <= data_in;
					case (addr)
						5'h00: Voice_1_Freq[i][7:0] <= data_in;
						5'h01: Voice_1_Freq[i][15:8]<= data_in;
						5'h02: Voice_1_Pw[i][7:0]   <= data_in;
						5'h03: Voice_1_Pw[i][11:8]  <= data_in[3:0];
						5'h04: Voice_1_Control[i]   <= data_in;
						5'h05: Voice_1_Att_dec[i]   <= data_in;
						5'h06: Voice_1_Sus_Rel[i]   <= data_in;
						5'h07: Voice_2_Freq[i][7:0] <= data_in;
						5'h08: Voice_2_Freq[i][15:8]<= data_in;
						5'h09: Voice_2_Pw[i][7:0]   <= data_in;
						5'h0a: Voice_2_Pw[i][11:8]  <= data_in[3:0];
						5'h0b: Voice_2_Control[i]   <= data_in;
						5'h0c: Voice_2_Att_dec[i]   <= data_in;
						5'h0d: Voice_2_Sus_Rel[i]   <= data_in;
						5'h0e: Voice_3_Freq[i][7:0] <= data_in;
						5'h0f: Voice_3_Freq[i][15:8]<= data_in;
						5'h10: Voice_3_Pw[i][7:0]   <= data_in;
						5'h11: Voice_3_Pw[i][11:8]  <= data_in[3:0];
						5'h12: Voice_3_Control[i]   <= data_in;
						5'h13: Voice_3_Att_dec[i]   <= data_in;
						5'h14: Voice_3_Sus_Rel[i]   <= data_in;
						5'h15: Filter_Fc[i][2:0]    <= data_in[2:0];
						5'h16: Filter_Fc[i][10:3]   <= data_in;
						5'h17: Filter_Res_Filt[i]   <= data_in;
						5'h18: Filter_Mode_Vol[i]   <= data_in;
					endcase
				end
			end
		end
	end
endgenerate

// Filter slot counter: 8 clocks per chip, chip = state[4:3]
reg [4:0] state;
always @(posedge clk) begin
	if(~&state) state <= state + 1'd1;
	if(ce_1m) state <= 0;
end

wire [1:0] n = state[4:3];

wire [15:0] F0;
sid_cutoff #(MULTI_FILTERS) sid_cutoff_inst
(
	.clock(clk),
	.mode(mode[n]),
	.cfg(cfg),
	.Fc(Filter_Fc[n]),
	.Fc_offset(fc_offset),
	.F0(F0),
	.ld_clk(ld_clk),
	.ld_addr(ld_addr),
	.ld_data(ld_data),
	.ld_wr(ld_wr)
);

wire [17:0] faudio;
sid_filter_n #(.CHIPS(N)) sid_filter_inst
(
	.clk(clk),
	.state(state[2:0]),
	.mode(mode[n]),

	.F0(F0),
	.Res_Filt(Filter_Res_Filt[n]),
	.Mode_Vol(Filter_Mode_Vol[n]),
	.voice1(voice_1[n]),
	.voice2(voice_2[n]),
	.voice3(voice_3[n]),
	.ext_in(22'sd0),

	.audio(faudio)
);

always @(posedge clk) if (state[2:0] == 6) audio[n] <= faudio;

// Register reads are combinational, as in the MEGA65 sid6581: the read-only
// registers, the write-only ones when loopback is set, and otherwise the
// last value written (open bus).
wire [1:0] rc = cs[0] ? 2'd0 : cs[1] ? 2'd1 : cs[2] ? 2'd2 : 2'd3;
reg  [7:0] rd;
always @(*) begin
	rd = bus_data[rc];
	case (addr)
		5'h19: rd = pot_x[rc];
		5'h1a: rd = pot_y[rc];
		5'h1b: rd = Misc_Osc3[rc];
		5'h1c: rd = Misc_Env3[rc];
		default: if (loopback) case (addr)
			5'h00: rd = Voice_1_Freq[rc][7:0];
			5'h01: rd = Voice_1_Freq[rc][15:8];
			5'h02: rd = Voice_1_Pw[rc][7:0];
			5'h03: rd = {4'd0, Voice_1_Pw[rc][11:8]};
			5'h04: rd = Voice_1_Control[rc];
			5'h05: rd = Voice_1_Att_dec[rc];
			5'h06: rd = Voice_1_Sus_Rel[rc];
			5'h07: rd = Voice_2_Freq[rc][7:0];
			5'h08: rd = Voice_2_Freq[rc][15:8];
			5'h09: rd = Voice_2_Pw[rc][7:0];
			5'h0a: rd = {4'd0, Voice_2_Pw[rc][11:8]};
			5'h0b: rd = Voice_2_Control[rc];
			5'h0c: rd = Voice_2_Att_dec[rc];
			5'h0d: rd = Voice_2_Sus_Rel[rc];
			5'h0e: rd = Voice_3_Freq[rc][7:0];
			5'h0f: rd = Voice_3_Freq[rc][15:8];
			5'h10: rd = Voice_3_Pw[rc][7:0];
			5'h11: rd = {4'd0, Voice_3_Pw[rc][11:8]};
			5'h12: rd = Voice_3_Control[rc];
			5'h13: rd = Voice_3_Att_dec[rc];
			5'h14: rd = Voice_3_Sus_Rel[rc];
			5'h15: rd = {5'd0, Filter_Fc[rc][2:0]};
			5'h16: rd = Filter_Fc[rc][10:3];
			5'h17: rd = Filter_Res_Filt[rc];
			5'h18: rd = Filter_Mode_Vol[rc];
			default: ;
		endcase
	endcase
end
assign data_out = rd;

assign audio0 = audio[0];
assign audio1 = audio[1];
assign audio2 = audio[2];
assign audio3 = audio[3];

endmodule
