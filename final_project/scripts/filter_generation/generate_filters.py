"""Generate three complex frequency-response banks for the spectrum data path."""
import argparse
import cmath
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]   # final_project/
NFFT = 512
SAMPLE_RATE = 16000
COEFF_SCALE = 1 << 16


def transform(values, inverse=False, length=None):
    n = length or len(values)
    sign = 1 if inverse else -1
    result = [sum(value * cmath.exp(sign * 2j * math.pi * k * j / n)
                  for j, value in enumerate(values)) for k in range(n)]
    return [value / n for value in result] if inverse else result


def round_away(value):
    return math.floor(value + 0.5) if value >= 0 else math.ceil(value - 0.5)


def default_filters(cutoff, taps):
    if not 0 < cutoff < SAMPLE_RATE / 2:
        raise ValueError("Cutoff must be between 0 and 8000 Hz.")
    if taps < 3 or taps > 257 or taps % 2 != 1:
        raise ValueError("Default FIR tap count must be odd and between 3 and 257.")
    center = (taps - 1) // 2
    low = []
    for i in range(taps):
        t = i - center
        ideal = 2 * cutoff / SAMPLE_RATE if t == 0 else math.sin(2 * math.pi * cutoff * t / SAMPLE_RATE) / (math.pi * t)
        low.append(ideal * (0.54 - 0.46 * math.cos(2 * math.pi * i / (taps - 1))))
    dc_gain = sum(low)
    low = [tap / dc_gain for tap in low]
    high = [-tap for tap in low]
    high[center] += 1.0
    return low, high


def load_response(path):
    """Accept 1..512 complex impulse taps or 2..512 full frequency samples.

    There is no IFFT audio output, so conjugate symmetry and the former
    overlap-save tap limit are no longer required.
    """
    document = json.loads(Path(path).read_text(encoding="utf-8-sig"))
    if not isinstance(document, dict):
        raise ValueError("A response file must contain a JSON object.")
    if document.get("sample_rate_hz", SAMPLE_RATE) != SAMPLE_RATE:
        raise ValueError("The audio sample rate is fixed at 16000 Hz.")
    if ("impulse_response" in document) == ("frequency_response" in document):
        raise ValueError("Supply exactly one of impulse_response or frequency_response.")
    frequency = "frequency_response" in document
    values = document["frequency_response" if frequency else "impulse_response"]
    values = [complex(*value) if isinstance(value, list) else complex(value) for value in values]
    if not (2 if frequency else 1) <= len(values) <= 512:
        raise ValueError("Supply 2..512 frequency samples or 1..512 impulse taps.")
    if any(not math.isfinite(z.real) or not math.isfinite(z.imag) for z in values):
        raise ValueError("Response values must be finite.")
    return transform(values, inverse=True) if frequency else values


def json_value(value):
    value = complex(value)
    return value.real if abs(value.imag) < 1e-12 else [value.real, value.imag]


def encode_response(taps):
    response = transform(taps, length=NFFT)
    words = []
    for k, coefficient in enumerate(response):
        re, im = round_away(coefficient.real * COEFF_SCALE), round_away(coefficient.imag * COEFF_SCALE)
        if not (-131072 <= re <= 131071 and -131072 <= im <= 131071):
            raise ValueError(f"Bin {k}: coefficient exceeds signed Q2.16 range [-2, 2); reduce the filter gain.")
        words.append(((im & 0x3FFFF) << 18) | (re & 0x3FFFF))
    return words


def write_bank(path, words):
    path.write_text("".join(f"{word:09x}\n" for word in words), encoding="ascii")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cutoff", type=float, default=2000, help="Default lp/hp crossover in Hz (default 2000).")
    parser.add_argument("--taps", type=int, default=129, help="Default Hamming FIR length (default 129).")
    parser.add_argument("--bank0", type=Path, help="Custom response JSON for SW0=0.")
    parser.add_argument("--bank1", type=Path, help="Custom response JSON for SW0=1.")
    parser.add_argument("--bank2", type=Path, help="Custom response JSON for bank 2, the bass filter (default 250 Hz LP).")
    parser.add_argument("--output", type=Path, default=ROOT / "src" / "mem")
    args = parser.parse_args()
    try:
        defaults = default_filters(args.cutoff, args.taps)
        banks = [load_response(path) if path else defaults[index]
                 for index, path in enumerate((args.bank0, args.bank1))]
        banks.append(load_response(args.bank2) if args.bank2 else default_filters(250, 129)[0])
        words = [encode_response(taps) for taps in banks]
    except (ValueError, OSError, TypeError, json.JSONDecodeError) as error:
        parser.error(str(error))
    args.output.mkdir(parents=True, exist_ok=True)
    for name, bank_words in zip(("filter_bank0.mem", "filter_bank1.mem", "lowpass_250hz.mem"), words):
        write_bank(args.output / name, bank_words)
    metadata = {"sample_rate_hz": SAMPLE_RATE, "fft_length": NFFT, "block_samples": 512,
                "default_cutoff_hz": args.cutoff, "coefficient_format": "signed 18-bit Q2.16, imag above real",
                "banks": [{"source": str(path) if path else ("lowpass", "highpass", "lowpass_250hz")[index],
                           "impulse_response": [json_value(value) for value in banks[index]]}
                          for index, path in enumerate((args.bank0, args.bank1, args.bank2))]}
    (args.output / "filters.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote three 512-bin coefficient banks to {args.output}")


if __name__ == "__main__":
    main()
