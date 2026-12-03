#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Measure single notes of a pitched instrument, to compare GM programs with reference recordings.

    python tools/gm_ref/measure.py <wav or dir>... --out table.json [--max-partials 32]

For each note (one WAV, one key, one velocity) it finds:
- the partials' frequencies and the inharmonicity B (least squares on f_n = n f0 sqrt(1 + B n^2));
- each partial's peak and its level at 60-100 ms (past the hammer's knock), relative to the
  strongest partial, and its decay, in two
  stages: early (0.05-0.5 s after its peak) and late (from 1.2 s to the end or the noise floor),
  in dB per second;
- the spectral slope just after the strike (dB per octave over partials 1-16, at 60-100 ms), the spectral centroid at 50 ms
  and 500 ms, the time the whole note takes to fall 20 and 40 dB;
- the peak (dBFS) and loudness: the loudest 400 ms (momentary, BS.1770) and the first 1.5 s
  integrated (LUFS).

The key and velocity come from the file name: GAK renders (`<program>_<note>_v<vel>.wav`, from
render_program.gd) or Open Samples names (`...Velocity <vel>-<note>--<name>.wav`).
Needs numpy and scipy. Reference recordings are only measured: nothing from them goes into a patch.
"""
import argparse, json, math, os, re, sys
import numpy as np
from scipy.io import wavfile
from scipy import signal

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "analyze"))
from analyze import read, integrated_lufs, _biquad_shelf, _biquad_hp  # noqa: E402


def key_and_velocity(path):
    name = os.path.basename(path)
    m = re.match(r"(\d+)_(\d+|chord\d+)_v(\d+)\.wav$", name)
    if m:
        k = m.group(2)
        return (int(k) if k.isdigit() else k), int(m.group(3))
    m = re.search(r"Velocity (\d+)-(\d+)--", name)
    if m:
        return int(m.group(2)), int(m.group(1))
    return None, None


def momentary_max(x, sr):
    """The loudest 400 ms block (BS.1770 K-weighting), LUFS."""
    b1, a1 = _biquad_shelf(sr)
    b2, a2 = _biquad_hp(sr)
    y = signal.lfilter(b2, a2, signal.lfilter(b1, a1, x, axis=0), axis=0)
    block, step = int(0.4 * sr), int(0.05 * sr)
    p = np.sum(y ** 2, axis=1)
    if len(p) < block:
        return -0.691 + 10 * math.log10(max(np.mean(p), 1e-12))
    c = np.concatenate([[0.0], np.cumsum(p)])
    z = (c[block::step] - c[:-block:step][: len(c[block::step])]) / block
    return -0.691 + 10 * math.log10(max(float(np.max(z)), 1e-12))


def onset(m, sr):
    pk = np.max(np.abs(m))
    i = int(np.argmax(np.abs(m) > pk * 10 ** (-40 / 20)))
    return max(0, i - int(0.002 * sr))


def find_partials(m, sr, f0_nom, max_n):
    """Peaks near n f0 sqrt(1 + B n^2), refitting f0 and B as partials are found."""
    seg = m[int(0.05 * sr): int(0.05 * sr) + int(1.0 * sr)]
    if len(seg) < sr // 4:
        seg = m
    nfft = 1 << 19
    spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), nfft))
    sdb = 20 * np.log10(spec + 1e-12)
    hz = sr / nfft
    floor = np.max(sdb) - 75
    f0, B = f0_nom, 0.0
    found = []
    for n in range(1, max_n + 1):
        guess = n * f0 * math.sqrt(1 + B * n * n)
        if guess > min(sr * 0.45, 18000):
            break
        half = min(0.25 * f0, 0.03 * guess + 2 * hz * 40)
        lo, hi = int((guess - half) / hz), int((guess + half) / hz)
        if hi <= lo + 2:
            continue
        j = lo + int(np.argmax(sdb[lo:hi]))
        if sdb[j] < floor or j <= lo or j >= hi - 1:
            continue
        a, b, c = sdb[j - 1], sdb[j], sdb[j + 1]
        d = 0.5 * (a - c) / (a - 2 * b + c) if (a - 2 * b + c) != 0 else 0.0
        f = (j + d) * hz
        found.append((n, f))
        if len(found) >= 3:
            ns = np.array([p[0] for p in found], float)
            fs = np.array([p[1] for p in found], float)
            k, c0 = np.polyfit(ns ** 2, (fs / ns) ** 2, 1)
            if c0 > 0:
                f0 = math.sqrt(c0)
                B = max(0.0, k / c0)
        elif n == 1:
            f0 = f
    return f0, B, found


def envelope(m, sr, f, bw):
    """A partial's amplitude over time (heterodyne and a zero-phase low-pass), at 200 frames a second."""
    t = np.arange(len(m)) / sr
    z = m * np.exp(-2j * np.pi * f * t)
    sos = signal.butter(4, bw, fs=sr, output="sos")
    e = np.abs(signal.sosfiltfilt(sos, z.real) + 1j * signal.sosfiltfilt(sos, z.imag)) * 2
    hop = sr // 200
    return e[::hop], 200.0


def fit_rate(edb, fr, t0, t1, floor):
    i0, i1 = int(t0 * fr), min(len(edb), int(t1 * fr))
    if i1 - i0 < 8:
        return None
    y = edb[i0:i1]
    ok = y > floor
    if np.sum(ok) < 8:
        return None
    x = np.arange(i0, i1)[ok] / fr
    return float(np.polyfit(x, y[ok], 1)[0])


def measure(path, max_n):
    sr, x = read(path)
    key, vel = key_and_velocity(path)
    m = np.mean(x, axis=1)
    i0 = onset(m, sr)
    xs, ms = x[i0:], m[i0:]
    res = {"file": os.path.basename(path), "key": key, "vel": vel,
           "peak_dbfs": round(20 * math.log10(max(np.max(np.abs(xs)), 1e-12)), 2),
           "lufs_momentary": round(momentary_max(xs, sr), 2),
           "lufs_1_5s": round(integrated_lufs(xs[: int(1.5 * sr)], sr), 2)}
    # The whole note's fall.
    env = np.sqrt(signal.sosfiltfilt(signal.butter(2, 20, fs=sr, output="sos"), ms ** 2).clip(1e-20))
    edb = 20 * np.log10(env + 1e-12)
    pk = int(np.argmax(edb))
    for drop in (20, 40):
        below = np.where(edb[pk:] < edb[pk] - drop)[0]
        res["t_minus%d_s" % drop] = round(float(below[0]) / sr, 3) if len(below) else None
    # Centroids.
    for name, t in (("centroid_50ms_hz", 0.05), ("centroid_500ms_hz", 0.5)):
        a = int(t * sr)
        w = ms[a: a + 4096]
        if len(w) == 4096:
            s = np.abs(np.fft.rfft(w * np.hanning(4096)))
            f = np.fft.rfftfreq(4096, 1 / sr)
            res[name] = round(float(np.sum(f * s) / max(np.sum(s), 1e-12)), 1)
    if not isinstance(key, int):
        return res
    f0_nom = 440.0 * 2 ** ((key - 69) / 12)
    f0, B, found = find_partials(ms, sr, f0_nom, max_n)
    res.update({"f0_hz": round(f0, 3), "cents_off": round(1200 * math.log2(f0 / f0_nom), 2), "B": B,
                "partials_found": len(found)})
    bw = max(3.0, min(0.35 * f0, 40.0))
    dur = len(ms) / sr
    parts = []
    for n, f in found:
        e, fr = envelope(ms, sr, f, bw)
        pdb = 20 * np.log10(e + 1e-12)
        j = int(np.argmax(pdb[: int(0.3 * fr)]))
        tp = j / fr
        floor = np.max(pdb) - 60
        lv = float(20 * np.log10(np.mean(e[int(0.06 * fr): int(0.1 * fr)]) + 1e-12))
        parts.append({"n": n, "hz": round(f, 2), "peak_db": float(pdb[j]), "level_db": lv, "t_peak_s": round(tp, 3),
                      "early_db_s": fit_rate(pdb, fr, tp + 0.05, tp + 0.5, floor),
                      "late_db_s": fit_rate(pdb, fr, 1.2, dur - 0.2, floor)})
    if parts:
        top = max(p["peak_db"] for p in parts)
        topl = max(p["level_db"] for p in parts)
        for p in parts:
            p["peak_db"] = round(p["peak_db"] - top, 2)
            p["level_db"] = round(p["level_db"] - topl, 2)
            for k in ("early_db_s", "late_db_s"):
                if p[k] is not None:
                    p[k] = round(p[k], 2)
        low = [p for p in parts if p["n"] <= 16]
        if len(low) >= 4:
            # The slope of the string's partials just after the strike (60-100 ms), past the hammer's knock.
            res["slope_db_oct"] = round(float(np.polyfit(np.log2([p["n"] for p in low]), [p["level_db"] for p in low], 1)[0]), 2)
    res["partials"] = parts
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("--out", required=True)
    ap.add_argument("--max-partials", type=int, default=32)
    a = ap.parse_args()
    files = []
    for p in a.inputs:
        if os.path.isdir(p):
            files += sorted(os.path.join(p, f) for f in os.listdir(p) if f.lower().endswith(".wav"))
        else:
            files.append(p)
    rows = []
    for f in files:
        try:
            rows.append(measure(f, a.max_partials))
        except Exception as e:  # keep going: one odd file shouldn't stop a table
            print("skip", f, e, file=sys.stderr)
    rows.sort(key=lambda r: (str(r["key"]).zfill(3), r["vel"] or 0))
    with open(a.out, "w") as fh:
        json.dump(rows, fh, indent=1)
    print("%d notes -> %s" % (len(rows), a.out))


if __name__ == "__main__":
    main()
