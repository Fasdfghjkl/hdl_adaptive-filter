//Copyright (C)2014-2025 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: Template file for instantiation
//Tool Version: V1.9.12.01 (64-bit)
//IP Version: 1.0
//Part Number: GW5AST-LV138PG484AC1/I0
//Device: GW5AST-138
//Device Version: C
//Created Time: Thu Apr 23 13:32:41 2026

//Change the instance name and port connections to the signal names
//--------Copy here to design--------

	nlms_fir your_instance_name(
		.clk(clk), //input clk
		.ini(ini), //input ini
		.rst_n(rst_n), //input rst_n
		.wr_en(wr_en), //input wr_en
		.i_data(i_data), //input [15:0] i_data
		.i_desire(i_desire), //input [15:0] i_desire
		.o_err(o_err), //output [15:0] o_err
		.out_sig(out_sig), //output out_sig
		.input_rdy(input_rdy) //output input_rdy
	);

//--------Copy end-------------------
