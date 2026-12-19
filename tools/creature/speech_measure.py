# SPDX-License-Identifier: Apache-2.0
"""What makes a recording sound like words: rhythm, joins and breaks, colour, hiss and melody.
python speech_measure.py name=glob [name=glob ...] [--json out.json]     (numpy, scipy; wav files)

For each group of recordings (a language, a voice, a creature):
  syl/s     syllables a second of speech (peaks of the 300-3000 Hz level)
  joined    share of neighbouring syllables that blend: the level between them falls less than 8 dB
  broken    share with a real stop between them: more than 20 dB
  run       syllables in a row without a break
  open      share of the time the mouth is open on a vowel (within 10 dB of its syllable's peak, voiced)
  hum       voiced but shut or narrow (m, n, l, b ...)
  hiss      unvoiced, its middle above 2.5 kHz
  shut      closures within the speech (25 dB down, under 0.2 s)
  uneven    how much neighbouring syllables differ in length (nPVI: 0 a machine gun, 60+ English)
  colour    how fast the spectrum's middle moves (octaves in 30 ms)
  vowel     the median open stretch (ms); long: its 90th percentile over the median
  level     syllables whose pitch stays within 1 semitone; rise, fall: those that move more; jump: between neighbours (semitones)
  range     pitch, 10th to 90th percentile (semitones); speed: semitones a second; in-syl: movement inside a syllable
"""
import glob
import json
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import find_peaks, resample_poly

SR, HOP = 16000, 80   # 5 ms


def load(f):
    sr, x = wavfile.read(f)
    x = x.astype(float)
    if x.ndim > 1:
        x = x.mean(1)
    g = np.gcd(sr, SR)
    x = resample_poly(x, SR // g, sr // g)
    return x / (np.abs(x).max() + 1e-9)


def frames(x, n):
    k = 1 + (len(x) - n) // HOP
    return np.lib.stride_tricks.sliding_window_view(x, n)[::HOP][:k]


def smooth(v, n):
    w = np.hanning(n + 2)[1:-1]
    return np.convolve(v, w / w.sum(), 'same')


def pitch(x, lo, hi):
    """Autocorrelation pitch a frame (Hz) and its strength."""
    n = int(SR * min(0.05, 3.0 / lo))
    X = frames(np.pad(x, (n // 2, n // 2)), n) * np.hanning(n)
    m = 2 ** int(np.ceil(np.log2(2 * n)))
    A = np.fft.irfft(np.abs(np.fft.rfft(X, m)) ** 2)[:, :n]
    W = np.fft.irfft(np.abs(np.fft.rfft(np.hanning(n), m)) ** 2)[:n]
    A = A / (A[:, :1] + 1e-9) / np.maximum(W / W[0], 0.05)
    a, b = int(SR / hi), min(int(SR / lo), n - 2)
    B = A[:, a:b] - 0.02 * np.log2(np.arange(a, b) / a)   # the shortest period that fits
    i = B.argmax(1)
    return SR / (i + a), A[np.arange(len(A)), i + a]


def measure(x, lo=60, hi=420):
    n = 320
    S = np.abs(np.fft.rfft(frames(np.pad(x, (n // 2, n // 2)), n) * np.hanning(n), 512)) ** 2
    F = np.fft.rfftfreq(512, 1 / SR)
    use = (F > 80) & (F < 7600)
    lf = np.log2(F[use])
    e = 10 * np.log10(smooth(S[:, use].sum(1), 5) + 1e-9)
    top = np.percentile(e, 95)
    if top - np.percentile(e, 4) < 33:   # too noisy to see the gaps
        return None
    mid = 10 * np.log10(smooth(S[:, (F > 300) & (F < 3000)].sum(1), 9) + 1e-9)
    cen = (S[:, use] * lf).sum(1) / (S[:, use].sum(1) + 1e-12)
    f0, vs = pitch(x, lo, hi)
    k = min(len(f0), len(e))
    e, mid, cen, f0, vs = e[:k], mid[:k], cen[:k], f0[:k], vs[:k]
    voiced = (vs > 0.5) & (e > top - 30)
    speech = e > top - 28
    # Pauses: longer than 0.2 s below that.
    pause = np.zeros(k, bool)
    i = 0
    while i < k:
        j = i
        while j < k and speech[j] == speech[i]:
            j += 1
        if not speech[i] and (j - i > 40 or i == 0 or j == k):
            pause[i:j] = True
        i = j
    talk = ~pause
    T = talk.sum() * 0.005
    if T < 0.4:
        return None
    pk, _ = find_peaks(mid, prominence=3, distance=14, height=np.percentile(mid, 95) - 22)
    pk = [p for p in pk if talk[p] and voiced[max(0, p - 4):p + 5].any()]
    joined = broken = pairs = 0
    runs, run = [], 1
    gaps = []
    for a, b in zip(pk[:-1], pk[1:]):
        if pause[a:b].any():
            runs.append(run)
            run = 1
            continue
        d = min(e[a], e[b]) - e[a:b].min()
        pairs += 1
        joined += d < 8
        gaps.append(b - a)
        if d > 20:
            broken += 1
            runs.append(run)
            run = 1
        else:
            run += 1
    runs.append(run)
    peak = np.full(k, -99.0)
    for p in pk:
        s = slice(max(0, p - 40), p + 41)
        peak[s] = np.maximum(peak[s], e[p])
    opened = voiced & (e > peak - 10) & (peak > -90)
    hiss = talk & ~voiced & speech & (cen > np.log2(2500))
    m = talk & speech
    c = np.abs(cen[6:] - cen[:-6])[m[6:] & m[:-6]]
    st = 12 * np.log2(f0)
    d = np.abs(st[4:] - st[:-4])
    ok = np.array([voiced[i:i + 5].all() for i in range(len(d))]) & (d < 5)
    inner, slope, mids = [], [], []
    for p in pk:
        a = b = p
        while a > 0 and voiced[a - 1] and abs(st[a - 1] - st[a]) < 1.5 and p - a < 24:
            a -= 1
        while b < k - 1 and voiced[b + 1] and abs(st[b + 1] - st[b]) < 1.5 and b - p < 24:
            b += 1
        if b - a > 8:
            inner.append(st[a:b].max() - st[a:b].min())
            q = (b - a) // 4 + 1
            slope.append(np.median(st[b - q:b]) - np.median(st[a:a + q]))
            mids.append((p, np.median(st[a:b])))
    sl = np.array(slope) if slope else np.full(1, np.nan)
    ju = [abs(b[1] - a[1]) for a, b in zip(mids[:-1], mids[1:]) if b[0] - a[0] < 60]
    o2 = np.r_[0, (opened & talk).astype(int), 0]
    ed = np.where(np.diff(o2))[0]
    rl = (ed[1::2] - ed[::2]) * 5.0
    rl = rl[rl >= 25]
    g = np.array(gaps, float)
    npvi = 100 * np.mean(np.abs(g[1:] - g[:-1]) / ((g[1:] + g[:-1]) / 2)) if len(g) > 2 else np.nan
    v = st[voiced]
    return {'syl/s': len(pk) / T, 'joined': 100 * joined / max(1, pairs), 'broken': 100 * broken / max(1, pairs), 'run': np.mean(runs),
            'open': 100 * (opened & talk).sum() / talk.sum(), 'hum': 100 * (voiced & ~opened & talk).sum() / talk.sum(), 'hiss': 100 * hiss.sum() / talk.sum(),
            'shut': 100 * (talk & (e < top - 25)).sum() / talk.sum(), 'uneven': npvi, 'colour': np.mean(c),
            'vowel': np.median(rl) if len(rl) else np.nan, 'long': np.percentile(rl, 90) / np.median(rl) if len(rl) > 3 else np.nan,
            'level': 100 * np.mean(np.abs(sl) < 1), 'rise': 100 * np.mean(sl >= 1), 'fall': 100 * np.mean(sl <= -1), 'jump': np.mean(ju) if ju else np.nan,
            'range': np.percentile(v, 90) - np.percentile(v, 10) if len(v) > 20 else np.nan, 'speed': np.mean(d[ok]) / 0.02 if ok.any() else np.nan,
            'in-syl': np.mean(inner) if inner else np.nan}


if __name__ == '__main__':
    out = {}
    args = sys.argv[1:]
    js = args[args.index('--json') + 1] if '--json' in args else None
    if js:
        i = args.index('--json')
        del args[i:i + 2]
    first = True
    for a in args:
        name, g = a.split('=', 1)
        lo, hi = 60, 420
        if '@' in g:   # name=glob@lo-hi: the pitch range to look in
            g, r = g.split('@')
            lo, hi = map(float, r.split('-'))
        rows = [m for f in sorted(glob.glob(g)) if (m := measure(load(f), lo, hi))]
        if not rows:
            print(name, 'no files')
            continue
        o = {q: float(np.nanmedian([r[q] for r in rows])) for q in rows[0]}
        out[name] = {**o, 'files': len(rows)}
        if first:
            print('%-14s %3s ' % ('', 'n') + ' '.join('%6s' % q for q in o))
            first = False
        print('%-14s %3d ' % (name, len(rows)) + ' '.join('%6.2f' % v if v < 10 else '%6.0f' % v for v in o.values()))
    if js:
        json.dump(out, open(js, 'w'), indent=1)
