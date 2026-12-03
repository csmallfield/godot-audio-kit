# SPDX-License-Identifier: Apache-2.0
"""Measures a struck sound (drum, bell, block, cymbal) as the synth plays one.

  python tools/gm_ref/strike_fit.py <wav>[,start_s[:end_s]] [--modes 14] [--fmax 1500] [--glide] [--base 60]

What it solves for, in order:
 1. the pitch drop after the strike (--glide): G semitones falling with a time constant, for all modes alike;
 2. the strongest modes below --fmax: frequency, decay (a second, slower one when it has it) and level, all solved
    together by least squares, so close modes don't claim each other's energy;
 3. what is left, band by band: a fast part (the slap) and a slow one (the shell, the body), as `cluster` bands.
Levels are absolute (an oscillator at that level reproduces the recording at peak 1), so the parts keep their balance.
Prints GDScript; numbers only, never audio. Needs numpy and scipy.
"""
import argparse
import sys
import warnings

import numpy as np
from scipy.io import wavfile
from scipy.optimize import nnls
from scipy.signal import butter, find_peaks, sosfiltfilt

warnings.filterwarnings("ignore")
BANDS = [90, 180, 350, 700, 1400, 2800, 5600, 11000]


def load(spec):
    f, _, t = spec.partition(",")
    sr, x = wavfile.read(f)
    x = x.astype(float)
    x = x.mean(1) if x.ndim > 1 else x
    if t:
        a, _, b = t.partition(":")
        x = x[int(float(a) * sr): int(float(b) * sr) if b else None]
    x /= np.abs(x).max()
    i = max(0, int(np.argmax(np.abs(x) > 0.04)) - int(0.0005 * sr))
    return sr, x[i:]


def warp(n, sr, g, tau):
    """The modes' common phase clock: seconds turned, with the pitch starting g semitones up."""
    t = np.arange(n) / sr
    return t if g == 0 else np.cumsum(2.0 ** (g * np.exp(-t / tau) / 12.0)) / sr


def basis(fs, taus, t, w):
    return np.concatenate([np.stack([np.exp(-t / d) * np.cos(2 * np.pi * f * w), np.exp(-t / d) * np.sin(2 * np.pi * f * w)]) for f, d in zip(fs, taus)]).T


def find_modes(x, sr, w, n_modes, fmin, fmax):
    """Peaks of the first 200 ms, resampled onto the phase clock so a drop doesn't smear them."""
    n = min(len(x), int(0.2 * sr))
    u = np.arange(0, w[n - 1], 1 / sr)
    y = np.interp(u, w[:n], x[:n])
    win = np.hanning(2 * len(y))[len(y):]
    N = 1 << 18
    d = 20 * np.log10(np.abs(np.fft.rfft(y * win, N)) + 1e-9)
    f = np.fft.rfftfreq(N, 1 / sr)
    g = (f > fmin) & (f < fmax)
    p, _ = find_peaks(np.where(g, d, -200), height=d[g].max() - 42, prominence=4, distance=int(4 * N / sr))
    p = p[np.argsort(-d[p])][:n_modes]
    return np.sort(f[p])


def decay(x, sr, w, f, t0=0.006):
    """The decay of the line at f on the phase clock: (fast, slow or None)."""
    n = min(len(x), int(1.2 * sr))
    k = x[:n] * np.exp(-2j * np.pi * f * w[:n])
    sos = butter(2, max(14.0, min(0.05 * f, 60.0)), fs=sr, output="sos")
    a = 20 * np.log10(np.abs(sosfiltfilt(sos, k.real) + 1j * sosfiltfilt(sos, k.imag)) + 1e-7)
    h = int(0.002 * sr)
    y = a[int(t0 * sr)::h]
    t = np.arange(len(y)) * 0.002
    pk = int(np.argmax(y[:60]))
    y, t = y[pk:], t[pk:]

    def fit(lo, hi):
        g = (y <= y[0] - lo) & (y >= y[0] - hi)
        if g.sum() < 5:
            return None
        j = np.where(g)[0]
        s = np.polyfit(t[j[0]:j[-1] + 1], y[j[0]:j[-1] + 1], 1)[0]
        return 8.686 / max(-s, 1.0)
    fast, slow = fit(0.5, 14), fit(20, 38)
    fast = fast or slow or 0.05
    return fast, slow if slow and slow > 1.9 * fast else None


def solve(x, sr, w, fs):
    n = min(len(x), int(0.45 * sr))
    t = np.arange(n) / sr
    F, D = [], []
    for f in fs:
        a, b = decay(x, sr, w, f)
        F.append(f)
        D.append(a)
        if b:
            F.append(f)
            D.append(b)
    A = basis(F, D, t, w[:n])
    c = np.linalg.lstsq(A.T @ A + 1e-3 * len(t) * 1e-3 * np.eye(A.shape[1]), A.T @ x[:n], rcond=None)[0]
    r = x.copy()
    r[:n] -= A @ c
    return F, D, np.hypot(c[0::2], c[1::2]), r, (r[:n] ** 2).sum() / (x[:n] ** 2).sum()


def clusters(r, sr):
    """The residual's bands: power(t) = A e^(-2t/fast) + B e^(-2t/slow), an octave each."""
    out = []
    for c in BANDS:
        if c * 0.71 > sr * 0.45:
            continue
        sos = butter(2, [c * 0.71, min(c * 1.41, sr * 0.48)], "band", fs=sr, output="sos")
        pad = int(0.05 * sr)
        y = sosfiltfilt(sos, np.pad(r, (pad, 0)))[pad:] ** 2
        hop = max(int(0.002 * sr), int(0.5 * sr / c))
        m = min(len(y) // hop, int(0.8 * sr / hop))
        e = y[: m * hop].reshape(m, hop).mean(1)
        t = (np.arange(m) + 0.5) * hop / sr
        e = np.maximum(e - np.median(e[-max(3, m // 8):]), 0)
        best = None
        wt = 1 / np.sqrt(e + e.max() * 1e-3)
        for a in (0.002, 0.003, 0.005, 0.007, 0.01, 0.014, 0.02, 0.028):
            for b in (0.04, 0.055, 0.075, 0.1, 0.14, 0.2, 0.28, 0.4):
                M = np.stack([np.exp(-2 * t / a), np.exp(-2 * t / b)]).T
                s, q = nnls(M * wt[:, None], e * wt)
                if best is None or q < best[0]:
                    best = (q, a, s[0], b, s[1])
        out.append((c, best[1], best[2], best[3], best[4]))
    return out


def rows(o, i):
    """Bands of one cluster (dB an octave, the loudest 0) and the oscillator level that gives their power."""
    p = np.array([b[i + 1] for b in o])
    top = p.max()
    lv = np.sqrt(2 * p.sum())
    return [[b[0], max(-40.0, 10 * np.log10(b[i + 1] / top + 1e-9)), b[i]] for b in o], lv


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("wav")
    ap.add_argument("--modes", type=int, default=14)
    ap.add_argument("--fmin", type=float, default=45.0)
    ap.add_argument("--fmax", type=float, default=1500.0)
    ap.add_argument("--glide", action="store_true")
    ap.add_argument("--base", type=float, default=0.0, help="the fundamental in Hz (default: the strongest mode)")
    a = ap.parse_args()
    sr, x = load(a.wav)
    best = None
    for g in ((0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0) if a.glide else (0.0,)):
        for tau in ((0.02, 0.035, 0.06, 0.1) if g else (0.05,)):
            w = warp(len(x), sr, g, tau)
            s = solve(x, sr, w, find_modes(x, sr, w, a.modes, a.fmin, a.fmax))
            if best is None or s[4] < best[0][4] - 1e-3:
                best = (s, g, tau)
    (F, D, A, r, res), g, tau = best
    f0 = a.base or F[int(np.argmax(A))]
    print("# %s: f0 %.1f Hz, drop %.1f st in %.0f ms, %.0f%% of the energy left to the clusters" % (a.wav.split("/")[-1], f0, g, tau * 1000, 100 * res))
    print("modes [ratio, dB, decay]: [%s]" % ", ".join("[%.3f, %.1f, %.3f]" % (f / f0, 20 * np.log10(m + 1e-6), d) for f, d, m in zip(F, D, A) if m > 0.004))
    o = clusters(r, sr)
    for i, n in ((1, "fast"), (3, "slow")):
        b, lv = rows(o, i)
        print("%s level %.3f: [%s]" % (n, lv, ", ".join("[%d, %.0f, %.3f]" % tuple(q) for q in b)))


if __name__ == "__main__":
    sys.exit(main())
