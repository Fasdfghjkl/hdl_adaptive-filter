//Copyright (C)2014-2026 GOWIN Semiconductor Corporation.
//All rights reserved.
//File Title: Timing Constraints file
//Tool Version: V1.9.12.01 (64-bit) 
//Created Time: 2026-05-15 21:25:28
create_clock -name clk -period 20 -waveform {0 10} [get_nets {clk}]
create_clock -name clk50 -period 20 -waveform {0 10} [get_pins {pll_sys_inst/u_pll/PLL_inst/CLKOUT0}]
create_clock -name sample_indc_125ksps -period 8000 -waveform {0 20} [get_nets {sample_indc_125ksps}]
create_clock -name adc0_sck -period 120.005 -waveform {0 60.002} [get_nets {adc0_sck}]
create_clock -name ad9744_sclk -period 20 -waveform {0 10} [get_nets {ad9744_sclk}]
create_clock -name sample_indc_250ksps -period 4000 -waveform {0 20} [get_nets {sample_indc_250ksps}]
create_clock -name sample_indc_20k83sps -period 47619.047 -waveform {0 23809.523} [get_nets {sample_indc_20k83sps}]
create_clock -name clk5_078 -period 196.928 -waveform {0 98.464} [get_pins {pll_sys_inst/u_pll/PLL_inst/CLKOUT1}]
set_clock_groups -exclusive -group [get_clocks {clk50}] -group [get_clocks {adc0_sck}]
set_clock_groups -exclusive -group [get_clocks {clk50}] -group [get_clocks {sample_indc_125ksps}] -group [get_clocks {sample_indc_250ksps}] -group [get_clocks {sample_indc_20k83sps}]
set_clock_groups -exclusive -group [get_clocks {clk50}] -group [get_clocks {ad9744_sclk}]
set_clock_groups -exclusive -group [get_clocks {clk50}] -group [get_clocks {clk5_078}]
set_operating_conditions -grade i -model fast -speed 1 -setup -hold
