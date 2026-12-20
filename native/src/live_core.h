// SPDX-License-Identifier: Apache-2.0
// The live mixer's engine, free of Godot types so it can be tested offline and
// driven from the audio thread. AKLiveStream owns one; its playback renders it.
//
// Signal flow per sample, mirroring AK.render_cues:
//   hits (pre-rendered buffers on an absolute frame timeline) + live voices
//     -> dry bus, and (scaled by each source's send) -> send bus
//   send bus -> Freeverb -> * return gain -> added to dry
//   dry -> master chain (gain, filters, end fade, limiter) -> out
#pragma once
#include "dsp.h"
#include "fx.h"

#include <algorithm>
#include <cstdint>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace ak {

struct Smooth {
	double v = 0.0, target = 0.0, k = 0.0;
	void reset(double x) { v = target = x; }
	void set(double x, double glide_s, int sr) {
		target = x;
		k = glide_s <= 0.0 ? 0.0 : std::exp(-1.0 / (glide_s * sr));
	}
	inline double tick() {
		v = target + (v - target) * k;
		return v;
	}
};

// A value drawn over the timeline (automation): straight lines between points
// (frame, value), held before the first and after the last. Frames rise
// strictly. AKAutomation.value_at is the same sum, so a bake matches.
struct Curve {
	std::vector<int64_t> f;
	std::vector<double> v;
	size_t at = 0;
	bool empty() const { return f.empty(); }
	inline double eval(int64_t frame) {
		const size_t n = f.size();
		if (frame <= f[0]) {
			return v[0];
		}
		if (frame >= f[n - 1]) {
			return v[n - 1];
		}
		if (at + 1 >= n || f[at] > frame) {
			at = 0;
		}
		while (f[at + 1] <= frame) {
			at++;
		}
		const double a = v[at], b = v[at + 1];
		if (a == b) {
			return a;
		}
		return a + (b - a) * ((double)(frame - f[at]) / (double)(f[at + 1] - f[at]));
	}
};

struct LiveBuf {
	std::vector<float> l, r;
};

// A continuously running synth voice whose parameters glide while it plays.
// LOOP plays a registered buffer (mixed to mono) round and round at a gliding
// `rate` (1 = as rendered), with 4-point Hermite interpolation.
struct LiveVoice {
	enum Shape { SINE, SAW, SQUARE, TRIANGLE, NOISE, LOOP };
	std::shared_ptr<const LiveBuf> loop;
	double pos = 0.0;
	Smooth rate;
	int shape = SINE;
	double phase = 0.0;
	uint32_t rng = 0x9E3779B9u;
	Smooth freq, gain, cutoff, q, pan, send, width, noise;
	// Multiplies the pitch of every shape (oscillator frequency, loop rate):
	// Doppler, or any other bend.
	Smooth pitch;
	LiveVoice() { pitch.reset(1.0); }
	SVF filt;
	bool filtered = true;
	double release = 1.0, release_k = 1.0;
	bool releasing = false;
	int counter = 0;
	int bus = 0;

	inline double white() {
		rng ^= rng << 13;
		rng ^= rng >> 17;
		rng ^= rng << 5;
		return (rng / 4294967295.0) * 2.0 - 1.0;
	}
	// One mono sample; `ok` false once the release has died away.
	double tick(int sr, bool &ok);
};

struct ChainStep {
	enum Type { GAIN, HIGHPASS1, LOWPASS1, SVF_FILTER, LIMIT, FADE_END, ROOM, ECHO, DRIVE, BITCRUSH };
	int type = GAIN;
	double gain = 1.0;
	double coef = 0.0;  // one-pole coefficient
	double ceiling = 1.0, release_k = 0.0, lim_g = 1.0;
	int mode = 0, stages = 1;
	int64_t start = 0, end = 0;
	double lp[2] = { 0.0, 0.0 };
	SVF svf[2][2];
	double cutoff = 1000.0, q = 0.707;
	// ROOM
	Freeverb fv;
	double room = 0.5, damp = 0.5, width = 1.0, mix = 0.2;
	bool small = false;
	// ECHO: w[i] = x[i] + fb * w[i - d]; out = x + mix * w[i - d]
	std::vector<float> line[2];
	int idx = 0;
	double fb = 0.35;
	// DRIVE / BITCRUSH
	double k = 1.0, norm = 1.0, steps = 128.0;
	int hold = 1;
	double held[2] = { 0.0, 0.0 };
	void reset(int sr);
};

struct LiveCore {
	using Buf = LiveBuf;
	struct Hit {
		std::shared_ptr<const Buf> buf;
		int64_t at = 0;
		float gl = 1.0f, gr = 1.0f, gs = 0.0f;
		int tag = 0;
		bool once = false;
		int bus = 0;
	};
	// A group of sources with a fader (gliding gain, scales dry and send), an
	// optional insert chain on the dry signal after the fader (a track's
	// effects; the send is taken before it), and optional ducking under
	// another bus (dry only). `peak_l/r` hold the loudest dry sample of the
	// last block, after everything (for meters).
	//
	// After the fader and before the inserts: a balance (`pan`, -1..1, dry
	// only: left or right turned down) and a send level (`send`, scales what
	// goes to the reverb), so a track's mix moves under notes already sounding.
	// Automation: `c_gain` (dB), `c_pan` and `c_send` are curves on the
	// timeline applied on top of those, and `fx_events` retune one insert
	// each at an exact frame (sorted by frame; `fx_next` is the next due).
	struct FxEvent {
		int64_t frame = 0;
		int index = 0;
		Fx fx;
	};
	struct Bus {
		Smooth gain;
		Smooth pan, send;
		Curve c_gain, c_pan, c_send;
		std::vector<FxEvent> fx_events;
		size_t fx_next = 0;
		int duck_source = -1;
		Ducker duck;
		FxChain fx;
		float peak_l = 0.0f, peak_r = 0.0f;
		std::vector<float> dl, dr, sl, sr;
		Bus() {
			gain.reset(1.0);
			pan.reset(0.0);
			send.reset(1.0);
		}
	};
	float out_peak_l = 0.0f, out_peak_r = 0.0f;
	std::map<int, Bus> buses;
	Bus &bus(int id) { return buses[id]; }

	std::mutex mutex;
	int sr = 48000;
	int64_t frame = 0;
	bool playing = false;

	std::unordered_map<int, std::shared_ptr<const Buf>> bufs;
	int next_buf = 1;
	std::vector<Hit> hits;

	bool reverb_on = false;
	double rv_room = 0.5, rv_damp = 0.5, rv_width = 1.0, rv_return = 1.0;
	bool rv_small = false;
	Freeverb reverb;
	// Reverb settings gliding to a new space (zones): feedback, damping,
	// width and return. Only touched while they move, so a still reverb is
	// bit-identical to an unzoned one.
	Smooth z_fb, z_damp, z_width, z_ret;
	bool z_moving = false;

	std::vector<ChainStep> chain;

	std::map<int, LiveVoice> voices;
	int next_voice = 1;

	std::vector<float> dl, dr, sl, sr_;

	// All of these expect `mutex` held by the caller.
	void seek(int64_t f);
	void render(float *out_l, float *out_r, int n);
};

} // namespace ak
