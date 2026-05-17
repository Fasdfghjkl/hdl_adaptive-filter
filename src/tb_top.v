`timescale 1ns/1ns

`define SIM

module tb_top();

reg         clk50;
reg         rstn;
wire        indc;

// idle
initial
begin
clk50 = 1'b1;
rstn = 1'b0;
// add
#100
rstn = 1'b1;
// add
end

//clk 50M
always #10 clk50 = ~clk50;

//add

// main module
top top_inst (
    .rstn(rstn),
    .clk50(clk50),

    .key0(1'b0),
    .key1(1'b0),

    .indc(indc)
);

// sim global reset
GSR GSR (
    .GSRI(1'b1)
);

endmodule
