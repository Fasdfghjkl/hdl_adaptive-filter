//Copyright (C)2014-2025 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: Template file for instantiation
//Tool Version: V1.9.12.01 (64-bit)
//IP Version: 1.2
//Part Number: GW5AST-LV138PG484AC1/I0
//Device: GW5AST-138
//Device Version: C
//Created Time: Fri May 15 21:06:50 2026

//Change the instance name and port connections to the signal names
//--------Copy here to design--------

	integer_division your_instance_name(
		.clk(clk), //input clk
		.rstn(rstn), //input rstn
		.dividend(dividend), //input [47:0] dividend
		.divisor(divisor), //input [31:0] divisor
		.quotient(quotient) //output [47:0] quotient
	);

//--------Copy end-------------------
