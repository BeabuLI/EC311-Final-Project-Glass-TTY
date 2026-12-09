"""Check arbitrary-response import and the supplied LP/HP coefficient banks."""
import json
import tempfile
import unittest
from pathlib import Path
from scripts.filter_generation.generate_filters import default_filters, encode_response, load_response, transform


class FilterTests(unittest.TestCase):
    def load_document(self, document):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "response.json"
            path.write_text(json.dumps(document))
            return load_response(path)

    def test_defaults(self):
        low, high = default_filters(2000, 129)
        lp, hp = transform(low, length=512), transform(high, length=512)
        self.assertAlmostEqual(sum(low), 1)
        self.assertAlmostEqual(sum(high), 0)
        self.assertGreater(abs(lp[32]), 0.99)   # 1 kHz passband
        self.assertLess(abs(lp[96]), 0.002)    # 3 kHz stopband
        self.assertLess(abs(hp[32]), 0.002)
        self.assertGreater(abs(hp[96]), 0.99)
        self.assertEqual(len(encode_response(low)), 512)
        self.assertTrue(any(word >> 18 for word in encode_response(low)))

    def test_arbitrary_complex_frequency_response(self):
        # A nonsymmetric real FIR has nontrivial magnitude AND phase.
        taps = [0.25, -0.375, 0.125, 0.5] + [0.0] * 251 + [0.25]
        response = transform(taps)
        imported = self.load_document({"sample_rate_hz": 16000,
            "frequency_response": [[z.real, z.imag] for z in response]})
        self.assertLess(max(abs(a - b) for a, b in zip(taps, imported)), 1e-12)
        expanded = transform(imported, length=512)
        self.assertLess(max(abs(expanded[2 * k] - response[k]) for k in range(256)), 1e-10)

    def test_512_tap_limit(self):
        taps = [0.0] * 511 + [1.0]
        self.assertEqual(self.load_document({"impulse_response": taps}), taps)
        with self.assertRaises(ValueError):
            self.load_document({"impulse_response": taps + [0.0]})

    def test_reject_invalid_input_and_overflow(self):
        with self.assertRaises(ValueError):
            self.load_document([])
        with self.assertRaises(ValueError):
            encode_response([2.0])
        with self.assertRaises(ValueError):
            self.load_document({"sample_rate_hz": 48000, "impulse_response": [1]})

    def test_accept_full_complex_512_response(self):
        taps = [0.0] * 300 + [complex(0.5, 0.25)]
        response = transform(taps, length=512)
        imported = self.load_document({"frequency_response": [[z.real, z.imag] for z in response]})
        self.assertLess(max(abs(a - b) for a, b in zip(imported, taps + [0]*211)), 1e-11)
        words = encode_response(imported)
        self.assertEqual(len(words), 512)


if __name__ == "__main__":
    unittest.main()
