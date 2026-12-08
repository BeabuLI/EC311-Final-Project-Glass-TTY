# Spectrum data interface for FPGA integration

## Modules and clocks

Instantiate [fft_audio_top](../../rtl/fft_audio_top.sv) to use the onboard PDM microphone, CPU RESET, SW0 and SW1. Instantiate [fft_spectrum](../../rtl/fft_spectrum.sv) if your top-level module already supplies signed 16-bit PCM at 16 kHz. Both expose the same spectrum data stream. The defaults are 32 bands and the supplied 2 kHz low-pass/high-pass banks plus a 250 Hz low-pass bank selected by SW1 up, overriding SW0.

The microphone frontend expects a 100 MHz `clk`. All data and handshake signals are in that clock domain. The PCM core uses synchronous active-high `rst`; the microphone frontend accepts the board's active-low `reset_n` and synchronizes reset release. If the VGA module uses a different pixel clock, cross domains through an appropriate asynchronous FIFO or dual-clock frame buffer. Do not sample the multi-bit spectrum buses directly with an unrelated clock.

When integrating into another Vivado project, add the frontend/core RTL plus [pdm_capture.sv](../../rtl/pdm_capture.sv), [pcm_fifo.sv](../../rtl/pcm_fifo.sv), and [frequency_bin_filter.sv](../../rtl/frequency_bin_filter.sv). Include the configured `fft_forward` IP and all three coefficient `.mem` files, including `lowpass_250hz.mem`, as project sources so Vivado stages them for synthesis and simulation. The PCM-only core needs the FFT, bin filter and coefficient files; it does not need the microphone frontend or FIFO. The inverse FFT IP is not a dependency.

The standalone [fft_spectrum_board](../../rtl/fft_spectrum_board.sv) connects the stream to an ILA with `band_ready=1`. It is a hardware validation wrapper, not the display implementation. Replace its ILA consumer with the other team's module, or instantiate the frontend in their top-level design.

## Stable interface

| Signal | Direction at producer | Width | Meaning |
|---|---|---|---|
| `band_index` | Output | 8 | Band number, 0 through NUM_BANDS-1 |
| `band_count` | Output | 9 | Constant configured band count, including 256 |
| `original_power` | Output | 64 | Unsigned sum of squared FFT components before H[k] |
| `filtered_power` | Output | 64 | Corresponding unsigned power after complex H[k] |
| `band_valid` | Output | 1 | A paired band and all its metadata are available |
| `band_ready` | Input | 1 | Consumer accepts the current band on this clock edge |
| `frame_last` | Output | 1 | This is the final band of the frame |
| `frame_id` | Output | 32 | Starts at zero after reset; increments after final-band transfer; wraps modulo 2^32 |
| `frame_filter` | Output | 2 | Response for the whole frame: 0=2 kHz LP, 1=2 kHz HP, 2=250 Hz LP |
| `data_reset` | Frontend output | 1 | Active-high synchronized reset/fault indication for the consumer |
| `data_error` | Frontend output | 1 | Sticky overrun/FFT-frame fault; CPU RESET clears it |
| `frame_error` | PCM core output | 1 | Sticky FFT framing error; synchronous rst clears it |

The data widths do not change with NUM_BANDS. The microphone frontend's remaining signals are `clk`, `reset_n`, `mic_data`, `sw_highpass`, `sw_lowpass250`, `mic_clk` and `mic_lrsel`. No spectrum bus needs a physical PACKAGE_PIN constraint when connected between modules inside the FPGA.

A transfer occurs **only at a rising clk edge with band_valid AND band_ready high**. When valid is high and ready is low, both powers, index, count, last, frame ID and selected-filter metadata remain unchanged. Signals may be undefined while valid is low. The producer never waits for ready before asserting valid.

Each frame emits exactly NUM_BANDS transfers in ascending order, and original/filtered powers always refer to the same microphone frame and same frequency interval. Both switches are synchronized. SW1 up selects mode 2 regardless of SW0; with SW1 down, SW0 chooses mode 0 or 1. The resulting mode is latched when the first PCM sample of a frame is accepted. Changes during the frame affect a later frame, never half of the current frame. Store both values from the same transfer together.

The core calculates all band sums before publishing them. Downstream logic should assemble a complete frame and commit it when `frame_last` transfers. On `data_reset`, discard any partial frame. A 60 Hz renderer can reuse the latest complete spectrum between data updates; no video timing is generated here.

## Band count and frequency mapping

Allowed compile-time NUM_BANDS values are 8, 16, 32, 64, 128 and 256; default 32. The FFT length stays 512, and the sample rate stays 16000 Hz.

- FFT-bin spacing: 16000/512 = 31.25 Hz.
- FFT values combined per output band: B = 256/NUM_BANDS.
- Band j contains k = j*B through (j+1)*B-1.
- Nominal band edges: j*8000/NUM_BANDS Hz through (j+1)*8000/NUM_BANDS Hz.

With 32 bands, band 0 covers 0 to below 250 Hz, band 4 starts at 1 kHz, band 8 starts at 2 kHz, and band 31 covers 7750 to below 8000 Hz. **DC k=0 is included. Nyquist k=256 and negative-frequency bins k=257..511 are excluded.** Every band therefore combines exactly the same number of FFT values. The final nominal edge is 8 kHz; there is no separate Nyquist-point output.

Set the parameter at the instantiation, for example:

```verilog
fft_audio_top #(.NUM_BANDS(64)) spectrum_source (
    .clk(clk100), .reset_n(cpu_reset_n),
    .mic_data(mic_data), .sw_highpass(sw0), .sw_lowpass250(sw1),
    .mic_clk(mic_clk), .mic_lrsel(mic_lrsel),
    .band_index(band_index), .band_count(band_count),
    .original_power(original_power), .filtered_power(filtered_power),
    .band_valid(band_valid), .band_ready(band_ready),
    .frame_last(frame_last), .frame_id(frame_id), .frame_filter(frame_filter),
    .data_reset(data_reset), .data_error(data_error)
);
```

For this repository's board wrapper, `scripts/create_project.tcl -tclargs 64` sets the corresponding top-level generic. This is a build-time choice and requires a new bitstream. Changing band count changes how much FFT detail is discarded; the display cannot recover detail already combined into a band.

## Numeric definition and display freedom

For a frame x[n] of signed 16-bit PCM values:

```text
X[k] = sum(n=0..511) x[n] * exp(-j*2*pi*k*n/512)
Y[k] = rounded_and_saturated_Q2.16_complex_multiply(X[k], H[k])
original_power[j] = sum(k in band j) (Re(X[k])^2 + Im(X[k])^2)
filtered_power[j] = sum(k in band j) (Re(Y[k])^2 + Im(Y[k])^2)
```

The AMD forward FFT is unscaled, natural order, with 16-bit input and 26-bit output components. The filter retains 26-bit signed components, rounding ties away from zero and saturating to that range. Squaring and band accumulation then use enough width to avoid overflow for all supported configurations. Both outputs are unsigned integer power in relative digital units. They are not PCM samples, amplitudes, floating-point values, watts, dB, calibrated sound pressure, or screen coordinates.

There is **no 1/N normalization, no one-sided doubling, and no averaging across bands or frames**. The window is rectangular: 512 consecutive samples, without a taper. Each frame represents 32 ms of audio and frames do not overlap, giving a nominal 31.25 updates/s when ready keeps up. Non-bin-centered tones can spread into neighboring FFT bins (spectral leakage). The original and filtered paths use the identical frame and scaling.

The downstream module may map P linearly, take sqrt(P) for magnitude, or calculate `10*log10(P/P_reference)` for a dB scale with a defined zero-power floor. Gain, smoothing, peak holding and pixel scaling are downstream choices. A larger frequency band sums more power for broadband signals; divide by B if comparing average power per FFT bin between configurations. No display processing is implemented in this project.

Only band powers are exported. Complex phase and the individual FFT values within a grouped band cannot be recovered from these outputs.

## Continuous microphone capture and consumer stalls

The frontend has a 512-sample PCM FIFO so the microphone can continue while the FFT processes a frame or the consumer briefly stalls. With continuous ready, processing is much faster than the 32 ms capture interval at the hardware clock.

The microphone itself cannot be backpressured. Buffer capacity is finite: do not hold ready low indefinitely. If capture fills the FIFO, data_error latches high, data_reset asserts, band_valid clears, and the pipeline stops until CPU RESET. The design deliberately avoids continuing with a time-discontinuous microphone frame after an overrun. Available stall time depends on FIFO occupancy and processing state; 512 samples represents 32 ms of storage, not a guarantee of 32 ms additional stall at every instant.

## Real-time operation and the FFT throttle setting

The design processes a live microphone stream continuously. It captures PCM at 16 kHz while the FFT, complex filter and band sums work on successive 512-sample frames. The FIFO holds samples arriving during computation. Each frame covers 32 ms, so the sustained spectrum update rate is 31.25 frames/s. A result includes the 32 ms observation window plus processing and capture-filter delay; microphone startup warmup is separate. Real-time operation requires keeping up with the input and bounding this delay.

Keep the AMD FFT **Throttle Scheme = Non-Realtime** for this implementation. This is the IP's AXI timing policy. The source supplies a new PCM value once per 6250 hardware clock cycles, using valid/ready to represent the gaps. AMD's Realtime throttle scheme imposes strict input timing after a frame begins and can reuse old data if a requested sample is absent. Changing that option alone would violate the current source's timing. See AMD's [Controlling the FFT Core](https://docs.amd.com/r/en-US/2026.1/pg109-xfft/Controlling-the-FFT-Core) and [input-channel halt behavior](https://docs.amd.com/r/en-US/pg109-xfft/event_data_in_channel_halt).

The display-side integration should accept each short band burst into a frame buffer, keeping `band_ready=1` while it arrives. Rendering can then read the most recent complete frame on its own schedule. The producer's real-time guarantee depends on a bounded consumer stall; holding ready low indefinitely will exhaust any finite capture buffer. The supplied board wrapper always accepts the stream.

The full development checkout includes a sustained deadline test; its testbench and vectors are not included in this source-only repository. That test supplies uninterrupted modeled 2 MHz PDM / 16 kHz PCM over eight frames, using 256 bands (the largest output burst). It checks PCM cadence, consecutive frame/band transfers, a 32 ms output cadence within 0.1 ms, a 2 ms deadline from the final accepted sample to the final band, and FIFO occupancy below 64 of 512 entries. The system clock is slowed to 4 MHz with the existing microphone-divider parameter adjusted to preserve the actual PDM/PCM rates, giving processing 25 times fewer cycles per audio interval than the 100 MHz hardware. The separate capture waveform/regression checks exercise the actual 100 MHz microphone clock divider. These checks assume `band_ready=1` and validate simulation behavior; physical microphone operation is a separate hardware check.

Validated in Vivado/XSim 2026.1 on 2026-12-01: **8 consecutive frames, 4096 accepted PCM samples, 256 bands/frame, 32.000 ms frame spacing, peak FIFO occupancy 21/512, and maximum final-sample-to-final-band latency 1.355250 ms at the 4 MHz stress clock**. No capture overrun or frame fault occurred. This is a sustained simulation result under the stated consumer contract, not a physical board measurement.

## Filter files

With SW1 down, SW0 down selects [filter_bank0.mem](../../coefficients/filter_bank0.mem), and SW0 up selects [filter_bank1.mem](../../coefficients/filter_bank1.mem). These remain complementary 129-tap Hamming low-pass/high-pass responses with a 2 kHz crossover. SW1 up overrides either SW0 position with [lowpass_250hz.mem](../../coefficients/lowpass_250hz.mem), a 129-tap Hamming low-pass with nominal 250 Hz cutoff (approximately -6 dB there). The live data path multiplies FFT values by H[k]; it performs no inverse FFT or time-domain convolution.

Each memory file has 512 nine-digit hex words. Bits [17:0] contain signed real Q2.16; bits [35:18] contain signed imaginary Q2.16. Each component must fit [-2, 2); 1.0 is encoded as 65536. Coefficients are loaded into the bitstream; changing files requires rebuilding.

The generator writes all three banks. `--bank0` and `--bank1` replace the SW0 responses, while `--bank2` replaces the SW1 override; without `--bank2`, it regenerates the supplied 250 Hz response. Each custom file accepts one of these JSON formats:

```json
{"sample_rate_hz":16000,"impulse_response":[0.25,0.5,0.25]}
```

```json
{"sample_rate_hz":16000,"frequency_response":[1,[0,-0.5],0,[0,0.5]]}
```

Values can be real numbers or `[real,imaginary]` pairs. Supply 1..512 impulse taps or 2..512 uniformly spaced full-spectrum frequency samples. Entry k of an M-sample response is H(k*16000/M Hz), including the negative-frequency half. A 512-entry frequency response specifies the hardware bins directly to coefficient precision. Shorter frequency responses are converted offline to an impulse response and evaluated on the 512-point grid. No bins are dropped to satisfy the former reconstruction tap limit. Conjugate symmetry is no longer required, because the outputs are powers rather than reconstructed real audio. An offline IDFT used by the Python loader does not instantiate an inverse FFT in the FPGA.

Use [generate_filters.py](../filterGeneration/generate_filters.py) to regenerate the coefficient banks, then rebuild using the [build guide](build_and_test.md). Simulation reference generation requires the full development testbench checkout.

## Board validation and ILA

The board top uses the supplied [master constraints](../../constraints/Nexys-4-DDR-Master.xdc). E3 is clk, C12 is reset_n, J15 is SW0, L16 is SW1, J5/H5/F5 are the microphone, and H17/K15 are the frame-heartbeat/error LEDs. A11 and D12 are held low to keep the former audio output disabled. The internal data buses are not constrained as external I/O.

The ILA has one 181-bit probe with two input pipeline stages. Its fields remain aligned:

| probe0 bits | Field |
|---|---|
| 180 | band_valid |
| 179 | frame_last |
| 178:177 | frame_filter[1:0] |
| 176:145 | frame_id |
| 144:136 | band_count |
| 135:128 | band_index |
| 127:64 | original_power |
| 63:0 | filtered_power |

Load the matching bitstream and debug_nets.ltx in Hardware Manager. Trigger on bit 180 becoming high to capture a band burst; only decode valid samples. This diagnostic wrapper is optional when the display team's consumer is connected. AMD documents the matching probe file in [Writing Debug Probes Information](https://docs.amd.com/r/en-US/ug908-vivado-programming-debugging/Writing-Debug-Probes-Information).

## Validation precision

The reference generator uses an independent floating-point DFT. The finest-band test also checks every real and imaginary FFT component against its rounded reference, with a 15-count limit. Power tolerances are propagated from conservative 16-count raw component and 65-count filtered component bounds; they are not arbitrary percentages of the measured band power. The validated vectors observed a maximum FFT component error of eight counts. Small leakage/stopband values therefore include finite-precision effects and should not be assumed to be exact zeros.

## SW1 priority regression

The full development checkout passed a dedicated SW1 regression on 2026-12-07. It checked modeled PDM input at 125 Hz and 1 kHz, all four switch combinations, changes during a frame, held metadata under backpressure, and the 250 Hz passband/stopband. The testbench is not included here. `frame_filter` is two bits; downstream consumers must use that width.
