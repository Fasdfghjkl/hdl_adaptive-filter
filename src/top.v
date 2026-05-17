// `define SIM

module top (
    input           rstn,
    `ifndef SIM
    input           clk,
    `else
    input           clk50,
    `endif

    input           key0,
    input           key1,

    output          indc,

    // ads8361
    input           adc0_sda,
    input           adc0_sdb,
    input           adc0_conv_busy,
    output          adc0_sck,
    output          adc0_csn,
    output          adc0_rd,
    output          adc0_cvst,
    output          addr0_sa0,

    // dac8550
    // output          dac0_sck,
    // output          dac0_sync_n,
    // output          dac0_dout

    // ad9744
    output  [13:0]  ad9744_sdata,
    output          ad9744_sclk
);

localparam SAMPLE_REFRESH_MAX_20K83SPS = 12'd2399;
localparam SAMPLE_REFRESH_MAX_125KSPS = 12'd399;
localparam SAMPLE_REFRESH_MAX_250KSPS = 8'd199;

// clk
wire            sys_rstn;
`ifdef SIM
assign sys_rstn = rstn;
`else
wire            clk50;
`endif

// global value
// key
`ifndef SIM
wire             key0_deb;
wire             key1_deb;
reg              key0_deb_dy0;
reg              key1_deb_dy0;
`endif
wire             key0_flag;
wire             key1_flag;
// sample_clk
reg    [11:0]    sample_freq_refresh_20k83sps;
reg    [11:0]    sample_freq_refresh_125ksps;
reg    [7:0]     sample_freq_refresh_250ksps;
reg              sample_indc_20k83sps;
reg              sample_indc_125ksps;
reg              sample_indc_250ksps;
// sin_sim_rom & mux
`ifdef SIM
reg    [11:0]    sin_rom_addr;
wire   [15:0]    sin_rom_data0;
wire   [15:0]    sin_rom_data1;
reg signed [15:0] sin_rom_data0_buf;
reg signed [15:0] sin_rom_data1_buf;
`endif
wire signed [15:0] dsp_data0;
wire signed [15:0] dsp_data1;
// fir_interpolator_5k
reg              fir_itp5k_valid;
wire signed [30:0] dsp_data0_lpf;
wire signed [30:0] dsp_data1_lpf;
wire signed [15:0] dsp_data0_lpf_16b;
wire signed [15:0] dsp_data1_lpf_16b;
// fir_interpolator_fix
reg              fir_itpf_valid;
wire signed [30:0] fir_itpf_odata;
wire signed [15:0] fir_itpf_odata_16b;
reg signed [15:0] fir_itpf_odata_16b_buf [15:0];
reg    [3:0]     fir_itpf_odata_buf_pot;
reg    [3:0]     fir_itpf_odata_val_pot;
reg signed [15:0] fir_itpf_odata_val;
wire             fir_itpf_ovalid;
reg              fir_itpf_ovalid_dy;
wire             fir_itpf_ovalid_trig;
// fir_nlms
reg              fir_nlms_wren;
wire             fir_nlms_ovild;
reg              fir_nlms_ovild_dy;
wire             fir_nlms_ovild_trig;
wire             fir_nlms_irdy;
wire signed [15:0] fir_nlms_oerr;
reg signed [15:0] fir_nlms_val;
// fir_interpolator
wire signed [30:0] fir_itp_odata;
wire signed [15:0] fir_itp_odata_16b;
reg signed [15:0] fir_itp_odata_16b_buf [31:0];
reg    [4:0]     fir_itp_odata_buf_pot;
reg    [4:0]     fir_itp_odata_val_pot;
reg signed [15:0] fir_itp_odata_val;
wire             fir_itp_ovalid;
reg              fir_itp_ovalid_dy;
wire             fir_itp_ovalid_trig;
// fir_oinitial
reg              fir_iitp_odata_mux;
wire signed [15:0] fir_iitp_odata;
// ads8361
wire            adc0_dvalid_trig;
wire signed [15:0] adc0_rda;
wire signed [15:0] adc0_rdb;
reg signed [15:0] adc0_rda_buf;
reg signed [15:0] adc0_rdb_buf;

// key
`ifndef SIM
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        key0_deb_dy0 <= 1'b0;
        key1_deb_dy0 <= 1'b0;
    end
    else begin
        key0_deb_dy0 <= key0_deb;
        key1_deb_dy0 <= key1_deb;
    end
end

assign key0_flag = key0_deb & ~key0_deb_dy0;

assign key1_flag = key1_deb & ~key1_deb_dy0;
`else
assign key0_flag = key0;

assign key1_flag = key1;
`endif

// indc
assign indc = fir_iitp_odata_mux;

// sample_clk
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sample_freq_refresh_20k83sps <= 12'b0;
    end
    else if(sample_freq_refresh_20k83sps == SAMPLE_REFRESH_MAX_20K83SPS) begin
        sample_freq_refresh_20k83sps <= 12'b0;
    end
    else begin
        sample_freq_refresh_20k83sps <= sample_freq_refresh_20k83sps + 1'b1;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sample_indc_20k83sps <= 1'b0;
    end
    else if(sample_freq_refresh_20k83sps == SAMPLE_REFRESH_MAX_20K83SPS - 1'b1) begin
        sample_indc_20k83sps <= 1'b1;
    end
    else begin
        sample_indc_20k83sps <= 1'b0;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sample_freq_refresh_125ksps <= 12'b0;
    end
    else if(sample_freq_refresh_125ksps == SAMPLE_REFRESH_MAX_125KSPS) begin
        sample_freq_refresh_125ksps <= 12'b0;
    end
    else begin
        sample_freq_refresh_125ksps <= sample_freq_refresh_125ksps + 1'b1;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sample_indc_125ksps <= 1'b0;
    end
    else if(sample_freq_refresh_125ksps == SAMPLE_REFRESH_MAX_125KSPS - 1'b1) begin
        sample_indc_125ksps <= 1'b1;
    end
    else begin
        sample_indc_125ksps <= 1'b0;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sample_freq_refresh_250ksps <= 8'b0;
    end
    else if(sample_freq_refresh_250ksps == SAMPLE_REFRESH_MAX_250KSPS) begin
        sample_freq_refresh_250ksps <= 8'b0;
    end
    else begin
        sample_freq_refresh_250ksps <= sample_freq_refresh_250ksps + 1'b1;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sample_indc_250ksps <= 1'b0;
    end
    else if(sample_freq_refresh_250ksps == SAMPLE_REFRESH_MAX_250KSPS - 1'b1) begin
        sample_indc_250ksps <= 1'b1;
    end
    else begin
        sample_indc_250ksps <= 1'b0;
    end
end

// sin_sim_rom & adc
`ifdef SIM
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sin_rom_addr <= 12'b0;
    end
    else if(sample_indc_125ksps == 1'b1) begin
        sin_rom_addr <= sin_rom_addr + 1'b1;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        sin_rom_data0_buf <= 16'b0;
        sin_rom_data1_buf <= 16'b0;
    end
    else begin
        sin_rom_data0_buf <= {~sin_rom_data0[15], sin_rom_data0[14:0]};
        sin_rom_data1_buf <= {~sin_rom_data1[15], sin_rom_data1[14:0]};
    end
end

assign dsp_data0 = sin_rom_data0_buf;

assign dsp_data1 = sin_rom_data1_buf;
`else
assign dsp_data0 = adc0_rda_buf;

assign dsp_data1 = adc0_rdb_buf;
`endif

// fir_interpolator_5k
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itp5k_valid <= 1'b0;
    end
    else if(sample_indc_125ksps == 1'b1) begin
        fir_itp5k_valid <= 1'b1;
    end
    else begin
        fir_itp5k_valid <= 1'b0;
    end
end

assign dsp_data0_lpf_16b = dsp_data0_lpf[30:15] + dsp_data0_lpf[14];

assign dsp_data1_lpf_16b = dsp_data1_lpf[30:15] + dsp_data1_lpf[14];

// fir_interpolator_fix
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itpf_valid <= 1'b0;
    end
    else if(sample_indc_125ksps == 1'b1) begin
        fir_itpf_valid <= 1'b1;
    end
    else begin
        fir_itpf_valid <= 1'b0;
    end
end

assign fir_itpf_odata_16b = fir_itpf_odata[30:15] + fir_itpf_odata[14];

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itpf_odata_buf_pot <= 4'b0;
    end
    else if(fir_itpf_ovalid == 1'b1) begin
        fir_itpf_odata_16b_buf[fir_itpf_odata_buf_pot] <= fir_itpf_odata_16b;
        fir_itpf_odata_buf_pot <= fir_itpf_odata_buf_pot + 1'b1;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itpf_odata_val <= 16'b0;
        fir_itpf_odata_val_pot <= 4'b0;
    end
    else if(sample_indc_250ksps == 1'b1) begin
        fir_itpf_odata_val <= fir_itpf_odata_16b_buf[fir_itpf_odata_val_pot];
        fir_itpf_odata_val_pot <= fir_itpf_odata_val_pot + 1'b1;
    end
    else if(fir_itpf_ovalid_trig == 1'b1) begin
        fir_itpf_odata_val_pot <= fir_itpf_odata_buf_pot;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itpf_ovalid_dy <= 16'b0;
    end
    else begin
        fir_itpf_ovalid_dy <= fir_itpf_ovalid;
    end
end

assign fir_itpf_ovalid_trig = fir_itpf_ovalid & ~fir_itpf_ovalid_dy;

// fir_nlms
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_nlms_wren <= 1'b0;
    end
    else if((sample_indc_20k83sps == 1'b1) && (fir_nlms_irdy == 1'b1)) begin
        fir_nlms_wren <= 1'b1;
    end
    else begin
        fir_nlms_wren <= 1'b0;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_nlms_ovild_dy <= 16'b0;
    end
    else begin
        fir_nlms_ovild_dy <= fir_nlms_ovild;
    end
end

assign fir_nlms_ovild_trig = fir_nlms_ovild & ~fir_nlms_ovild_dy;

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_nlms_val <= 16'b0;
    end
    else if(fir_nlms_ovild_trig == 1'b1) begin
        fir_nlms_val <= fir_nlms_oerr;
    end
end

// fir_interpolator
assign fir_itp_odata_16b = fir_itp_odata[30:15] + fir_itp_odata[14];

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itp_odata_buf_pot <= 5'b0;
    end
    else if(fir_itp_ovalid == 1'b1) begin
        fir_itp_odata_16b_buf[fir_itp_odata_buf_pot] <= fir_itp_odata_16b;
        fir_itp_odata_buf_pot <= fir_itp_odata_buf_pot + 1'b1;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itp_odata_val <= 16'b0;
        fir_itp_odata_val_pot <= 5'b0;
    end
    else if(sample_indc_250ksps == 1'b1) begin
        fir_itp_odata_val <= fir_itp_odata_16b_buf[fir_itp_odata_val_pot];
        fir_itp_odata_val_pot <= fir_itp_odata_val_pot + 1'b1;
    end
    else if(fir_itp_ovalid_trig == 1'b1) begin
        fir_itp_odata_val_pot <= fir_itp_odata_buf_pot;
    end
end

always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_itp_ovalid_dy <= 1'b0;
    end
    else begin
        fir_itp_ovalid_dy <= fir_itp_ovalid;
    end
end

assign fir_itp_ovalid_trig = fir_itp_ovalid & ~fir_itp_ovalid_dy;

// fir_oinitial
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        fir_iitp_odata_mux <= 1'b0;
    end
    else if(key1_flag == 1'b1) begin
        fir_iitp_odata_mux <= ~fir_iitp_odata_mux;
    end
end

assign fir_iitp_odata = (fir_iitp_odata_mux == 1'b0) ? fir_itp_odata_val : fir_itpf_odata_val;

// ads8361
always @(posedge clk50 or negedge sys_rstn) begin
    if(sys_rstn == 1'b0) begin
        adc0_rda_buf <= 16'b0;
        adc0_rdb_buf <= 16'b0;
    end
    else if(adc0_dvalid_trig == 1'b1) begin // mult2
        adc0_rda_buf <= adc0_rda << 1;
        adc0_rdb_buf <= adc0_rdb << 1;
    end
end

// sp_adc
`ifdef SIM
signal_mix_16bit_sp signal_mix_16bit_sp_inst0 (
    .dout(sin_rom_data0), //output [15:0] dout

    .clk(clk50), //input clk
    .oce(sys_rstn), //input oce
    .ce(sys_rstn), //input ce
    .reset(~sys_rstn), //input reset
    .wre(1'b0), //input wre
    .ad(sin_rom_addr), //input [11:0] ad

    .din(16'b0) //input [15:0] din
);
signal_16bit_sp signal_16bit_sp_inst0 (
    .dout(sin_rom_data1), //output [15:0] dout

    .clk(clk50), //input clk
    .oce(sys_rstn), //input oce
    .ce(sys_rstn), //input ce
    .reset(~sys_rstn), //input reset
    .wre(1'b0), //input wre
    .ad(sin_rom_addr), //input [11:0] ad

    .din(16'b0) //input [15:0] din
);
`endif

// fir_interpolator_5k
fir_interpolator_5k fir_interpolator_5k_inst0 (
	.clk(clk50), //input clk
	.rstn(sys_rstn), //input rstn

	.fir_rfi_o(), //output fir_rfi_o
	.fir_valid_i(fir_itp5k_valid), //input fir_valid_i
	.fir_sync_i(fir_itp5k_valid), //input fir_sync_i
	.fir_data_i(dsp_data0), //input [15:0] fir_data_i
	.fir_valid_o(), //output fir_valid_o
	.fir_sync_o(), //output fir_sync_o

	.fir_data_o(dsp_data0_lpf) //output [30:0] fir_data_o
);
fir_interpolator_5k fir_interpolator_5k_inst1 (
	.clk(clk50), //input clk
	.rstn(sys_rstn), //input rstn

	.fir_rfi_o(), //output fir_rfi_o
	.fir_valid_i(fir_itp5k_valid), //input fir_valid_i
	.fir_sync_i(fir_itp5k_valid), //input fir_sync_i
	.fir_data_i(dsp_data1), //input [15:0] fir_data_i
	.fir_valid_o(), //output fir_valid_o
	.fir_sync_o(), //output fir_sync_o

	.fir_data_o(dsp_data1_lpf) //output [30:0] fir_data_o
);

// fir_interpolator_fix
fir_interpolator_fix fir_interpolator_fix_inst0 (
	.clk(clk50), //input clk
	.rstn(sys_rstn), //input rstn

	.fir_rfi_o(), //output fir_rfi_o
	.fir_valid_i(fir_itpf_valid), //input fir_valid_i
	.fir_sync_i(fir_itpf_valid), //input fir_sync_i
	.fir_data_i(dsp_data0), //input [15:0] fir_data_i
	.fir_valid_o(fir_itpf_ovalid), //output fir_valid_o
	.fir_sync_o(), //output fir_sync_o

	.fir_data_o(fir_itpf_odata) //output [30:0] fir_data_o
);

// fir_nlms
// nlms_fir nlms_fir_inst0 (
// 	.clk(clk50), //input clk
// 	.ini(~sys_rstn), //input ini
// 	.rst_n(sys_rstn), //input rst_n
// 	.wr_en(fir_nlms_wren), //input wr_en

// 	// .i_data(dsp_data1), //input [15:0] i_data
// 	// .i_desire(dsp_data0), //input [15:0] i_desire
//     .i_data(dsp_data1_lpf_16b), //input [15:0] i_data
// 	.i_desire(dsp_data0_lpf_16b), //input [15:0] i_desire
// 	.o_err(fir_nlms_oerr), //output [15:0] o_err

// 	.out_sig(fir_nlms_ovild), //output out_sig
// 	.input_rdy(fir_nlms_irdy) //output input_rdy
// );
assign fir_nlms_irdy = 1'b1;

nlms_filter nlms_filter_inst (
    .clk(clk50),
    .rst_n(sys_rstn),

    .in_update(key1_flag),

    .valid_in(fir_nlms_wren),
    .d_in(dsp_data0_lpf_16b),
    .x_in(dsp_data1_lpf_16b),

    .valid_out(fir_nlms_ovild),
    .e_out(fir_nlms_oerr)
);

// fir_interpolator
fir_interpolator fir_interpolator_inst0 (
	.clk(clk50), //input clk
	.rstn(sys_rstn), //input rstn

	.fir_rfi_o(), //output fir_rfi_o
	.fir_valid_i(fir_nlms_ovild_trig), //input fir_valid_i
	.fir_sync_i(fir_nlms_ovild_trig), //input fir_sync_i
	.fir_data_i(fir_nlms_val), //input [15:0] fir_data_i
	.fir_valid_o(fir_itp_ovalid), //output fir_valid_o
	.fir_sync_o(), //output fir_sync_o

	.fir_data_o(fir_itp_odata) //output [30:0] fir_data_o
);

// key
`ifndef SIM
key_debounce key_debounce_inst0 (
    .clk(clk50),      // 50MHz
    .rstn(sys_rstn),

    .in(key0),
    .out(key0_deb)
);
key_debounce key_debounce_inst1 (
    .clk(clk50),      // 50MHz
    .rstn(sys_rstn),

    .in(key1),
    .out(key1_deb)
);
`endif

// pll_clk
`ifndef SIM
pll_sys pll_sys_inst (
    .clkin(clk), //input  clkin
    .init_clk(clk), //input  init_clk

    .clkout0(clk50), //output  clkout0
    .clkout1(), //output  clkout1

    .lock(sys_rstn), //output  lock
    .reset(~rstn) //input  reset
);
`endif

// ads8361
ads8361_mode0 ads8361_mode0_inst0 (
    .clk(clk50),
    .rst_n(sys_rstn),

    .conv_contin(sample_indc_125ksps),
    .rdata_a(adc0_rda),
    .rdata_b(adc0_rdb),
    .rdata_valid_trig(adc0_dvalid_trig),

    .sdata_a_in(adc0_sda),
    .sdata_b_in(adc0_sdb),
    .adc_conv_busy(adc0_conv_busy),
    .sclock(adc0_sck),
    .cs_n(adc0_csn),
    .adc_read(adc0_rd),
    .adc_convst(adc0_cvst),
    .addr_sel_a0(addr0_sa0)
);

// dac8550
// dac8550 dac8550_inst0 (
//     .clk(clk50),
//     .rst_n(sys_rstn),

//     .send_start(sample_indc_250ksps),
//     // .send_data({2'b0, fir_iitp_odata}),
//     .send_data({2'b0, dsp_data1}),
//     .send_ready(),

//     .sck(dac0_sck),
//     .sync_n(dac0_sync_n),
//     .dout(dac0_dout)
// );

// ad9744
ad9744 ad9744_inst0 (
    .clk(clk50),
    .rstn(sys_rstn),

    .send_indc(sample_indc_250ksps),
    
    .send_data({~fir_iitp_odata[15], fir_iitp_odata[14:2]}),
    .pdata(ad9744_sdata),
    .dclk(ad9744_sclk)
);

endmodule
