"""Independent floating-point DFT references for all supported band counts."""
import math
from optional.filterGeneration.generate_filters import ROOT, transform, round_away, encode_response, write_bank


def signed18(value):
    return value - (1 << 18) if value & (1 << 17) else value


def read_bank(path):
    words = [int(line, 16) for line in path.read_text().split()]
    return [complex(signed18(w & 0x3ffff), signed18(w >> 18)) / 65536 for w in words]


def write_values(path, values, digits=16):
    mask = (1 << (4*digits)) - 1
    path.write_text("".join(f"{int(value) & mask:0{digits}x}\n" for value in values), encoding="ascii")


def main():
    output = ROOT / "tb/vectors"
    output.mkdir(exist_ok=True)
    samples = []
    for frame in range(8):
        for n in range(512):
            if frame == 0: value = 0
            elif frame == 1: value = 1000
            elif frame in (2, 3): value = round_away(7000*math.sin(2*math.pi*n/16) + 5000*math.cos(6*math.pi*n/16))
            elif frame == 4: value = ((n*32999+1367) % 65536)-32768
            elif frame == 5: value = 12000 if n % 2 == 0 else -12000
            elif frame == 6: value = 18000 if n == 511 else 0
            else: value = round_away(9000*math.sin(2*math.pi*50.5*n/512))
            samples.append(value)
    write_values(output / "spec_input.mem", samples, 4)
    banks = [read_bank(ROOT / f"coefficients/filter_bank{k}.mem") for k in range(2)]
    custom_taps = [[complex(0.5, 0.25)], [0.0]*300 + [complex(0.25, -0.375)]]
    for k, taps in enumerate(custom_taps):
        write_bank(output / f"spec_custom_bank{k}.mem", encode_response(taps))
    custom = [read_bank(output / f"spec_custom_bank{k}.mem") for k in range(2)]
    spectra = [transform(samples[512*f:512*(f+1)]) for f in range(8)]
    write_values(output / "spec_fft_re.mem", [round_away(z.real) for frame in spectra for z in frame], 8)
    write_values(output / "spec_fft_im.mem", [round_away(z.imag) for frame in spectra for z in frame], 8)
    for count in (8, 16, 32, 64, 128, 256):
        size = 256 // count
        for prefix, responses in (("", banks), ("custom_", custom)):
            if prefix and count != 32: continue
            raw, filtered, raw_tol, filtered_tol = [], [], [], []
            for f, spectrum in enumerate(spectra):
                selected = responses[f % 2]
                for band in range(count):
                    x = spectrum[band*size:(band+1)*size]
                    y = [value * selected[band*size+i] for i, value in enumerate(x)]
                    if band == 0:
                        # HDL zeroes the DC bin (k=0) before summing.
                        x = [0j] + list(x[1:])
                        y = [0j] + list(y[1:])
                    raw.append(round_away(sum(abs(value)**2 for value in x)))
                    filtered.append(round_away(sum(abs(value)**2 for value in y)))
                    # Conservative component-error bounds for the fixed-point
                    # FFT and rounded Q2.16 multiplication, rather than a
                    # relative tolerance which hides errors in near-zero bands.
                    # 16 counts per FFT component; after a general Q2.16
                    # complex gain each component is bounded by 4*16+1=65.
                    # The fine-band HDL test also checks every FFT component.
                    raw_tol.append(math.ceil(sum(32*(abs(z.real)+abs(z.imag))+512 for z in x))+1)
                    filtered_tol.append(math.ceil(sum(130*(abs(z.real)+abs(z.imag))+8450 for z in y))+1)
            for name, values in (("raw", raw), ("filtered", filtered), ("raw_tol", raw_tol), ("filtered_tol", filtered_tol)):
                write_values(output / f"spec_{prefix}{name}_{count}.mem", values)
    print("Wrote eight DFT reference frames for 8/16/32/64/128/256 bands and full complex custom responses.")


if __name__ == "__main__":
    main()
