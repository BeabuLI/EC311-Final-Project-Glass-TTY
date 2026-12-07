#!/usr/bin/env python3
"""Make time-domain FIR taps for the audio output from Tim's filter banks.

Tim's coefficients/filter_bank{0,1}.mem hold H[k] for a 512-point FFT
(Q2.16, imag in [35:18], real in [17:0]). Each H[k] is the DFT of a
127-tap linear-phase FIR placed at n = 1..127, so the inverse DFT gives
those taps back exactly. They are written as signed Q1.17 (18-bit, 5 hex
digits), 128 entries, the last one zero.

    python3 audio_output/make_fir.py     # writes audio_output/fir_lp.mem, fir_hp.mem

No numpy needed.
"""
import cmath
import math
import os
import sys

N_FFT = 512
NTAPS = 127
FIRST = 1                       # taps live at n = 1..127
FRAC = 17                       # Q1.17
QMAX, QMIN = (1 << 17) - 1, -(1 << 17)


def load_bank(path):
    H = []
    for line in open(path):
        line = line.strip()
        if not line:
            continue
        v = int(line, 16)
        re, im = v & 0x3FFFF, (v >> 18) & 0x3FFFF
        re -= (1 << 18) if re >= (1 << 17) else 0
        im -= (1 << 18) if im >= (1 << 17) else 0
        H.append(complex(re, im) / 65536.0)
    assert len(H) == N_FFT, f"{path}: {len(H)} entries"
    return H


def impulse_response(H):
    return [sum(H[k] * cmath.exp(2j * math.pi * k * n / N_FFT) for k in range(N_FFT)).real / N_FFT
            for n in range(N_FFT)]


def response_db(taps, f_hz, fs=16000.0):
    w = 2 * math.pi * f_hz / fs
    g = abs(sum(t * cmath.exp(-1j * w * n) for n, t in enumerate(taps)))
    return 20 * math.log10(max(g, 1e-12))


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    jobs = [("filter_bank0.mem", "fir_lp.mem"), ("filter_bank1.mem", "fir_hp.mem")]
    for src, dst in jobs:
        h = impulse_response(load_bank(os.path.join(root, "coefficients", src)))
        outside = max(abs(h[n]) for n in range(N_FFT) if not FIRST <= n < FIRST + NTAPS)
        if outside > 1e-6:
            sys.exit(f"{src}: response not confined to n={FIRST}..{FIRST + NTAPS - 1} ({outside:g})")
        q = [max(QMIN, min(QMAX, round(h[FIRST + i] * (1 << FRAC)))) for i in range(NTAPS)]
        with open(os.path.join(here, dst), "w") as f:
            for v in q + [0]:
                f.write(f"{v & 0x3FFFF:05x}\n")
        qt = [v / (1 << FRAC) for v in q]
        pts = ", ".join(f"{f} Hz {response_db(qt, f):6.1f} dB" for f in (250, 1000, 2000, 3000, 5000, 7500))
        print(f"{dst}: {NTAPS} taps from {src}; {pts}")


if __name__ == "__main__":
    main()
