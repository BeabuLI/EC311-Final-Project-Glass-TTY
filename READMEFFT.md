# FPGA microphone spectrum processor

This project converts mono microphone audio into **original and filtered frequency-band powers** for another module in the same FPGA to display.

```text
Microphone -> PDM capture -> PCM FIFO -> FFT -> filter -> band powers
```

## Modules

- [pdm_capture.sv](rtl/pdm_capture.sv): converts one-bit microphone data (PDM) into 16-bit audio samples (PCM).
- [pcm_fifo.sv](rtl/pcm_fifo.sv): buffers audio samples during processing.
- **fft_forward IP:** converts 512 audio samples into frequency components; recreated by [create_project.tcl](scripts/create_project.tcl).
- [frequency_bin_filter.sv](rtl/frequency_bin_filter.sv): applies the selected frequency response.
- [fft_spectrum.sv](rtl/fft_spectrum.sv): connects FFT/filter processing and calculates band powers.
- [fft_audio_top.sv](rtl/fft_audio_top.sv): complete microphone-to-spectrum module for the display team to connect to.
- [fft_spectrum_board.sv](rtl/fft_spectrum_board.sv): board top; connects pins, LEDs, and the ILA debugger.

## Inputs

- **Clock:** 100 MHz from the Nexys4 DDR / Nexys A7-100T.
- **Microphone:** onboard mono PDM audio.
- **CPU RESET:** restarts capture and processing.
- **SW0:** down = 2 kHz low-pass; up = 2 kHz high-pass, while SW1 is down.
- **SW1:** up = 250 Hz low-pass, overriding SW0. Down restores SW0 selection. Switch changes apply at the next audio-frame start.
- **band_ready:** receiver is ready to accept a band.

## Outputs

Read these together; each output describes **one band**:

- **band_index:** frequency-band number. Default: 0-31, each covering 250 Hz; band 4 covers 1000 to below 1250 Hz.
- **original_power / filtered_power:** unsigned 64-bit power before/after filtering. Larger means stronger. `[63:0]` means one number's bits.
- **band_count:** the configured number of bands, normally 32.
- **band_valid:** data is meaningful. A rising clock transfers it when **band_valid AND band_ready** are high.
- **frame_id / frame_last:** identify the audio frame and mark its final band.
- **frame_filter[1:0]:** selected filter: 0 = 2 kHz low-pass, 1 = 2 kHz high-pass, 2 = 250 Hz low-pass.
- **data_reset / data_error:** reset/partial-frame discard and fault indicators.

The frontend drives microphone clock/channel-select pins. **LD0 blinks as frames complete; LD1 indicates an error.** Inspect the internal spectrum data through the ILA.

Defaults: **32 linear bands, 16 kHz audio, 31.25 updates/s**. `NUM_BANDS` supports 8, 16, 32, 64, 128, or 256; rebuilding is required to change it. Filter responses are replaceable. VGA/CRT drawing and audio playback are outside this project.

## Build

For a source-only branch, keep `rtl/`, `constraints/`, all three filter `.mem` files in `coefficients/` (including `lowpass_250hz.mem`), [create_project.tcl](scripts/create_project.tcl), and this README. With **Vivado 2026.1** on PATH, run from the project root:

```powershell
vivado -mode batch -source scripts/create_project.tcl
```

Then open the generated [Vivado project](vivado/fft_audio.xpr) and choose **Generate Bitstream**. The script recreates the FFT/ILA IP; the `tb/` folder and existing generated Vivado files are not required for hardware builds.

Optional guides: [interface and integration](optional/docs/spectrum_interface.md) and [build and verification](optional/docs/build_and_test.md). Filter-generation tools are in `optional/filterGeneration/`. Testbenches and generated build files are not included in this source-only checkout.
