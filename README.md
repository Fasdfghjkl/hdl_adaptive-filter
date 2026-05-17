# hdl_adaptive filter

This repository contains a complete Digital Signal Processing (DSP) hardware project based on the **Gowin GW5AST** series FPGA platform. The system implements high-speed external analog signal acquisition, multi-rate digital signal processing (FIR low-pass/interpolation), **Normalized Least Mean Squares (NLMS) adaptive filtering for noise cancellation**, and pure signal output via a high-speed DAC.

The project supports a `SIM` macro definition to easily switch between simulation mode and physical board deployment, facilitating algorithm verification without hardware.

## Core Features

* **Core Algorithm: Hardware NLMS Adaptive Filter**
  * Supports up to 625 filter taps (configurable).
  * Built-in Dynamic Mu (step size) control logic to balance convergence speed and steady-state error.
  * Utilizes Block RAM (BRAM) for historical data and weight storage. Features a fully pipelined Multiply-Accumulate (MAC) architecture supporting Q15/Q31 high-precision fixed-point arithmetic to prevent overflow.
* **Multi-rate System & FIR Filtering**
  * Generates multiple sampling rate timebases (20.83ksps, 125ksps, 250ksps).
  * Integrates multi-stage FIR filters, including a 5kHz low-pass filter (`fir_interpolator_5k`) and multi-stage FIR interpolators for anti-aliasing and smooth output.
* **High-Speed ADC/DAC Drivers**
  * **ADC**: Custom-developed **ADS8361** (Mode 0) driver, supporting dual-channel high-speed parallel reading.
  * **DAC**: Supports **AD9744** 14-bit high-speed parallel DAC output. The codebase also reserves a SPI driver module for the **DAC8550**.
* **Flexible Hardware Interaction**
  * On-board button support with hardware debouncing (`key_debounce.v`).
  * Supports dynamic switching of the system output source via buttons (raw interpolated signal vs. pure signal after adaptive filtering).
  * Supports manual triggering of forced NLMS weight updates.

## Directory Structure & Modules

| File Name | Functional Description |
| :--- | :--- |
| `top.v` | Top-level module responsible for cross-clock domain control, multi-rate generation, sub-module instantiation, and Simulation/Synthesis conditional compilation. |
| `nlms_filter.v` | Core algorithm module implementing the NLMS adaptive filter, including hardware divider instantiation and dynamic step size control. |
| `ads8361_mode0.v` | ADS8361 ADC control logic, generating SPI clocks, state machines, and dual-channel data retrieval. |
| `ad9744.v` | AD9744 DAC interface module, implementing clock synchronization and transmission of 14-bit parallel data. |
| `dac8550.v` | DAC8550 driver module (standby), implementing state-machine-controlled SPI data transmission. |
| `key_debounce.v` | Key debounce module, providing ~20ms stable debounce logic under a 50MHz clock. |

## Development Environment & Dependencies

* **FPGA Chip:** Gowin GW5AST Series
* **IDE:** Gowin EDA
* **External IP Cores (Must be generated via Gowin IP Core Generator):**
  * **PLL (`pll_sys`)**: Used to multiply/divide the external input clock to the required system clock `clk50` (50MHz).
  * **BRAM (`bram_sdp`)**: Simple Dual-Port RAM used for caching data and weights in `nlms_filter.v` (width and depth must match code parameters).
  * **Integer Division (`integer_division`)**: Used in the NLMS normalization step to calculate the reciprocal of the energy.
  * **FIR Filters (`fir_interpolator_5k`, `fir_interpolator_fix`, `fir_interpolator`)**: Hardware FIR IP cores.

## Getting Started

### 1. Hardware Synthesis & Board Testing
1. Select the corresponding chip model.
2. Add all `.v` source files from this repository to the project.
3. Use the Gowin EDA IP Core Generator to generate the missing IP cores mentioned above (PLL, BRAM, Hardware Divider, FIR) according to your system requirements.
4. **Comment out** the `` `define SIM `` macro definition at the top of `top.v`.
5. Write the `.cst` physical constraint file to bind clocks, resets, buttons, ADS8361, and AD9744 pins.
6. Synthesize, Place & Route, generate the Bitstream file, and program it to the development board.

### 2. Simulation Mode
The project features a comprehensive simulation path. If the `` `define SIM `` macro is enabled:
* The top-level module will bypass the real hardware ADC interface.
* It will automatically instantiate built-in ROMs (`signal_mix_16bit_sp` and `signal_16bit_sp` containing simulated sine wave/noise data) and feed them directly into the DSP processing pipeline.
* It is recommended to use **ModelSim** or **Gowin's integrated simulation tool** for waveform verification. You can observe the convergence process among `dsp_data0` (noisy reference signal), `dsp_data1` (mixed signal), and `fir_nlms_oerr` (extracted valid signal).

## Button Operations (Hardware Mode)

* **Key 0**: Used as a system critical logic trigger (depends on underlying pin binding).
* **Key 1**:
  * **Single Click**: Manually triggers the NLMS filter step size reset (`in_update` signal).
  * **Output Switch**: Toggles the `fir_iitp_odata_mux` state to compare the NLMS-filtered signal with the raw interpolated signal.

## Algorithm Principle: NLMS Filter
The `nlms_filter.v` module in this project uses the following formulas to implement adaptive filtering of time series:
1. **Filter Output**: $y(n) = \mathbf{w}^T(n) \cdot \mathbf{x}(n)$
2. **Error Calculation**: $e(n) = d(n) - y(n)$
3. **Energy Estimation & Normalization**: $P_x = \sum x^2 + \epsilon$
4. **Weight Update**: $\mathbf{w}(n+1) = \mathbf{w}(n) + \frac{\mu}{P_x} \cdot e(n) \cdot \mathbf{x}(n)$

*Note: The code implements a unique dynamic $\mu$ (step size) scheduling mechanism and automatically triggers a fast-convergence mode (Auto-Update / VSS Trigger) when a sudden change in error energy is detected.*
