// SPDX-License-Identifier: Apache-2.0
#include "live_core.h"
#include "flush.h"

#include <algorithm>

namespace ak {

double LiveVoice::tick(int sr, bool &ok) {
	double f = freq.tick();
	double g = gain.tick();
	double c = cutoff.tick();
	double qq = q.tick();
	double w = width.tick();
	double nz = noise.tick();
	const double pm = pitch.tick();
	double dt = f * pm / sr;
	double v;
	switch (shape) {
		case SAW:
			v = 2.0 * phase - 1.0 - blep(phase, dt);
			break;
		case SQUARE: {
			double ww = std::clamp(w, 0.01, 0.99);
			v = phase < ww ? 1.0 : -1.0;
			v += blep(phase, dt);
			double p2 = phase - ww;
			p2 -= std::floor(p2);
			v -= blep(p2, dt);
			break;
		}
		case TRIANGLE:
			v = 1.0 - 4.0 * std::fabs(phase - 0.5);
			break;
		case NOISE:
			v = 0.0;
			nz = 1.0;
			break;
		case LOOP: {
			const int len = loop ? (int)loop->l.size() : 0;
			if (len < 4) {
				v = 0.0;
				break;
			}
			const float *L = loop->l.data();
			const float *R = loop->r.data();
			const int i0 = (int)pos;
			const double t = pos - i0;
			auto at = [&](int i) -> double {
				i %= len;
				if (i < 0) {
					i += len;
				}
				return 0.5 * ((double)L[i] + (double)R[i]);
			};
			const double xm1 = at(i0 - 1), x0 = at(i0), x1 = at(i0 + 1), x2 = at(i0 + 2);
			const double c1 = 0.5 * (x1 - xm1);
			const double c2 = xm1 - 2.5 * x0 + 2.0 * x1 - 0.5 * x2;
			const double c3 = 0.5 * (x2 - xm1) + 1.5 * (x0 - x1);
			v = ((c3 * t + c2) * t + c1) * t + x0;
			pos += std::max(0.0, rate.tick() * pm);
			if (pos >= len) {
				pos = std::fmod(pos, (double)len);
			}
			break;
		}
		default:
			v = std::sin(TAU * phase);
	}
	if (nz > 0.0) {
		v = v * (1.0 - nz) + white() * nz;
	}
	phase += dt;
	phase -= std::floor(phase);
	if (filtered) {
		if ((counter++ & 15) == 0) {
			filt.set_q(qq);
			filt.set_cutoff(c, sr);
		}
		v = filt.tick(v, 0);
	}
	if (releasing) {
		release *= release_k;
		if (release < 1e-5) {
			ok = false;
		}
	}
	return v * g * release;
}

void ChainStep::reset(int sr) {
	lp[0] = lp[1] = 0.0;
	lim_g = 1.0;
	held[0] = held[1] = 0.0;
	if (type == ROOM) {
		fv.setup(sr, room, damp, width, small);
	}
	if (type == ECHO) {
		for (auto &l : line) {
			std::fill(l.begin(), l.end(), 0.0f);
		}
		idx = 0;
	}
	for (int ch = 0; ch < 2; ch++) {
		for (int s = 0; s < 2; s++) {
			svf[ch][s] = SVF();
			svf[ch][s].set_q(q);
			svf[ch][s].set_cutoff(cutoff, sr);
		}
	}
}

void LiveCore::seek(int64_t f) {
	frame = f < 0 ? 0 : f;
	if (reverb_on) {
		reverb.setup(sr, rv_room, rv_damp, rv_width, rv_small);
	}
	for (ChainStep &s : chain) {
		s.reset(sr);
	}
	for (auto &kv : buses) {
		kv.second.duck.env = 0.0;
		Bus &b = kv.second;
		b.gain.v = b.gain.target;
		b.pan.v = b.pan.target;
		b.send.v = b.send.target;
		b.fx.setup(sr);
		// Each automated insert takes the settings it has at the new position:
		// its last event at or before it.
		std::vector<int> last(b.fx.fx.size(), -1);
		b.fx_next = 0;
		while (b.fx_next < b.fx_events.size() && b.fx_events[b.fx_next].frame <= frame) {
			const int idx = b.fx_events[b.fx_next].index;
			if (idx >= 0 && idx < (int)last.size()) {
				last[idx] = (int)b.fx_next;
			}
			b.fx_next++;
		}
		for (size_t i = 0; i < last.size(); i++) {
			if (last[i] >= 0) {
				b.fx.fx[i].retune(b.fx_events[last[i]].fx);
			}
		}
	}
	hits.erase(std::remove_if(hits.begin(), hits.end(), [](const Hit &h) { return h.once; }), hits.end());
}

void LiveCore::render(float *out_l, float *out_r, int n) {
	const ak::FlushDenormals flush;
	if ((int)dl.size() < n) {
		dl.resize(n);
		dr.resize(n);
		sl.resize(n);
		sr_.resize(n);
	}
	std::fill(dl.begin(), dl.begin() + n, 0.0f);
	std::fill(dr.begin(), dr.begin() + n, 0.0f);
	std::fill(sl.begin(), sl.begin() + n, 0.0f);
	std::fill(sr_.begin(), sr_.begin() + n, 0.0f);
	const int64_t f0 = frame, f1 = frame + n;
	buses[0];
	for (auto &kv : buses) {
		Bus &b = kv.second;
		if ((int)b.dl.size() < n) {
			b.dl.resize(n);
			b.dr.resize(n);
			b.sl.resize(n);
			b.sr.resize(n);
		}
		std::fill(b.dl.begin(), b.dl.begin() + n, 0.0f);
		std::fill(b.dr.begin(), b.dr.begin() + n, 0.0f);
		std::fill(b.sl.begin(), b.sl.begin() + n, 0.0f);
		std::fill(b.sr.begin(), b.sr.begin() + n, 0.0f);
	}

	bool any_done = false;
	for (const Hit &h : hits) {
		const int64_t len = (int64_t)h.buf->l.size();
		const int64_t s = std::max(h.at, f0), e = std::min(h.at + len, f1);
		if (h.once && h.at + len <= f1) {
			any_done = true;
		}
		if (s >= e) {
			continue;
		}
		Bus &b = bus(h.bus);
		if ((int)b.dl.size() < n) {
			b.dl.assign(n, 0.0f);
			b.dr.assign(n, 0.0f);
			b.sl.assign(n, 0.0f);
			b.sr.assign(n, 0.0f);
		}
		const float *bl = h.buf->l.data() + (s - h.at);
		const float *br = h.buf->r.data() + (s - h.at);
		float *pl = b.dl.data() + (s - f0);
		float *pr = b.dr.data() + (s - f0);
		const int m = (int)(e - s);
		for (int i = 0; i < m; i++) {
			pl[i] += bl[i] * h.gl;
			pr[i] += br[i] * h.gr;
		}
		if (h.gs > 0.0f) {
			float *ql = b.sl.data() + (s - f0);
			float *qr = b.sr.data() + (s - f0);
			for (int i = 0; i < m; i++) {
				ql[i] += bl[i] * h.gs;
				qr[i] += br[i] * h.gs;
			}
		}
	}
	if (any_done) {
		hits.erase(std::remove_if(hits.begin(), hits.end(),
						   [f1](const Hit &h) { return h.once && h.at + (int64_t)h.buf->l.size() <= f1; }),
				hits.end());
	}

	for (auto it = voices.begin(); it != voices.end();) {
		LiveVoice &v = it->second;
		Bus &b = bus(v.bus);
		if ((int)b.dl.size() < n) {
			b.dl.assign(n, 0.0f);
			b.dr.assign(n, 0.0f);
			b.sl.assign(n, 0.0f);
			b.sr.assign(n, 0.0f);
		}
		bool ok = true;
		for (int i = 0; i < n && ok; i++) {
			double x = v.tick(sr, ok);
			double p = v.pan.tick();
			double a = (std::clamp(p, -1.0, 1.0) + 1.0) * PI * 0.25;
			double gl = std::cos(a) * SQRT2, gr = std::sin(a) * SQRT2;
			double snd = v.send.tick();
			b.dl[i] += (float)(x * gl);
			b.dr[i] += (float)(x * gr);
			if (snd > 0.0) {
				b.sl[i] += (float)(x * gl * snd);
				b.sr[i] += (float)(x * gr * snd);
			}
		}
		it = ok ? std::next(it) : voices.erase(it);
	}

	// Faders, then ducking (sources first, so a ducked bus hears its source
	// after that source's fader), then sum into the master dry and send.
	for (int pass = 0; pass < 2; pass++) {
		for (auto &kv : buses) {
			Bus &b = kv.second;
			const bool ducked = b.duck_source >= 0 && b.duck_source != kv.first && buses.count(b.duck_source);
			if (ducked != (pass == 1)) {
				continue;
			}
			if (b.gain.v != 1.0 || b.gain.target != 1.0) {
				for (int i = 0; i < n; i++) {
					const double g = b.gain.tick();
					b.dl[i] = (float)(b.dl[i] * g);
					b.dr[i] = (float)(b.dr[i] * g);
					b.sl[i] = (float)(b.sl[i] * g);
					b.sr[i] = (float)(b.sr[i] * g);
				}
			}
			if (!b.c_gain.empty()) {
				for (int i = 0; i < n; i++) {
					const double g = std::pow(10.0, b.c_gain.eval(f0 + i) / 20.0);
					b.dl[i] = (float)(b.dl[i] * g);
					b.dr[i] = (float)(b.dr[i] * g);
					b.sl[i] = (float)(b.sl[i] * g);
					b.sr[i] = (float)(b.sr[i] * g);
				}
			}
			if (b.pan.v != 0.0 || b.pan.target != 0.0) {
				for (int i = 0; i < n; i++) {
					const double p = b.pan.tick();
					if (p > 0.0) {
						b.dl[i] = (float)(b.dl[i] * (1.0 - p));
					} else if (p < 0.0) {
						b.dr[i] = (float)(b.dr[i] * (1.0 + p));
					}
				}
			}
			if (!b.c_pan.empty()) {
				for (int i = 0; i < n; i++) {
					const double p = b.c_pan.eval(f0 + i);
					if (p > 0.0) {
						b.dl[i] = (float)(b.dl[i] * (1.0 - p));
					} else if (p < 0.0) {
						b.dr[i] = (float)(b.dr[i] * (1.0 + p));
					}
				}
			}
			if (b.send.v != 1.0 || b.send.target != 1.0) {
				for (int i = 0; i < n; i++) {
					const double g = b.send.tick();
					b.sl[i] = (float)(b.sl[i] * g);
					b.sr[i] = (float)(b.sr[i] * g);
				}
			}
			if (!b.c_send.empty()) {
				for (int i = 0; i < n; i++) {
					const double g = b.c_send.eval(f0 + i);
					b.sl[i] = (float)(b.sl[i] * g);
					b.sr[i] = (float)(b.sr[i] * g);
				}
			}
			if (!b.fx.empty()) {
				for (int i = 0; i < n; i++) {
					while (b.fx_next < b.fx_events.size() && b.fx_events[b.fx_next].frame <= f0 + i) {
						const FxEvent &e = b.fx_events[b.fx_next++];
						if (e.index >= 0 && e.index < (int)b.fx.fx.size()) {
							b.fx.fx[e.index].retune(e.fx);
						}
					}
					double l = b.dl[i];
					double r = b.dr[i];
					b.fx.tick(l, r);
					b.dl[i] = (float)l;
					b.dr[i] = (float)r;
				}
			}
			if (ducked) {
				const Bus &src = buses[b.duck_source];
				for (int i = 0; i < n; i++) {
					const double x = std::max(std::fabs((double)src.dl[i]), std::fabs((double)src.dr[i]));
					const double g = b.duck.tick(x);
					b.dl[i] = (float)(b.dl[i] * g);
					b.dr[i] = (float)(b.dr[i] * g);
				}
			}
		}
	}
	for (auto &kv : buses) {
		Bus &b = kv.second;
		float pl = 0.0f, pr = 0.0f;
		for (int i = 0; i < n; i++) {
			pl = std::max(pl, std::fabs(b.dl[i]));
			pr = std::max(pr, std::fabs(b.dr[i]));
		}
		b.peak_l = pl;
		b.peak_r = pr;
		for (int i = 0; i < n; i++) {
			dl[i] += b.dl[i];
			dr[i] += b.dr[i];
			sl[i] += b.sl[i];
			sr_[i] += b.sr[i];
		}
	}

	if (reverb_on) {
		for (int i = 0; i < n; i++) {
			if (z_moving) {
				reverb.fb = z_fb.tick();
				reverb.damp = z_damp.tick();
				const double w = z_width.tick();
				reverb.w1 = w * 0.5 + 0.5;
				reverb.w2 = (1.0 - w) * 0.5;
				rv_return = z_ret.tick();
				if (std::fabs(z_fb.v - z_fb.target) < 1e-7 && std::fabs(z_damp.v - z_damp.target) < 1e-7 &&
						std::fabs(z_width.v - z_width.target) < 1e-7 && std::fabs(z_ret.v - z_ret.target) < 1e-7) {
					z_moving = false;
				}
			}
			float wl, wr;
			reverb.process(sl[i], sr_[i], wl, wr);
			dl[i] += (float)(wl * rv_return);
			dr[i] += (float)(wr * rv_return);
		}
	}

	for (ChainStep &s : chain) {
		switch (s.type) {
			case ChainStep::GAIN:
				for (int i = 0; i < n; i++) {
					dl[i] = (float)(dl[i] * s.gain);
					dr[i] = (float)(dr[i] * s.gain);
				}
				break;
			case ChainStep::HIGHPASS1:
			case ChainStep::LOWPASS1: {
				const bool hp = s.type == ChainStep::HIGHPASS1;
				float *ch[2] = { dl.data(), dr.data() };
				for (int c = 0; c < 2; c++) {
					double acc = s.lp[c];
					for (int i = 0; i < n; i++) {
						acc += s.coef * (ch[c][i] - acc);
						ch[c][i] = hp ? (float)(ch[c][i] - (float)acc) : (float)acc;
					}
					s.lp[c] = acc;
				}
				break;
			}
			case ChainStep::SVF_FILTER: {
				float *ch[2] = { dl.data(), dr.data() };
				for (int c = 0; c < 2; c++) {
					for (int st = 0; st < s.stages; st++) {
						for (int i = 0; i < n; i++) {
							ch[c][i] = (float)s.svf[c][st].tick(ch[c][i], s.mode);
						}
					}
				}
				break;
			}
			case ChainStep::FADE_END:
				for (int i = 0; i < n; i++) {
					const int64_t f = f0 + i;
					if (f < s.start) {
						continue;
					}
					double g = 0.0;
					if (f < s.end) {
						g = double(s.end - f) / std::max<double>(1.0, double(s.end - s.start));
						g *= g;
					}
					dl[i] = (float)(dl[i] * g);
					dr[i] = (float)(dr[i] * g);
				}
				break;
			case ChainStep::ROOM:
				for (int i = 0; i < n; i++) {
					float wl, wr;
					s.fv.process(dl[i], dr[i], wl, wr);
					dl[i] = (float)(dl[i] + wl * s.mix);
					dr[i] = (float)(dr[i] + wr * s.mix);
				}
				break;
			case ChainStep::ECHO: {
				const int d = (int)s.line[0].size();
				for (int i = 0; i < n; i++) {
					float el = s.line[0][s.idx], er = s.line[1][s.idx];
					s.line[0][s.idx] = (float)(dl[i] + el * s.fb);
					s.line[1][s.idx] = (float)(dr[i] + er * s.fb);
					dl[i] = (float)(dl[i] + el * s.mix);
					dr[i] = (float)(dr[i] + er * s.mix);
					if (++s.idx == d) {
						s.idx = 0;
					}
				}
				break;
			}
			case ChainStep::DRIVE:
				for (int i = 0; i < n; i++) {
					dl[i] = (float)(std::tanh(dl[i] * s.k) * s.norm);
					dr[i] = (float)(std::tanh(dr[i] * s.k) * s.norm);
				}
				break;
			case ChainStep::BITCRUSH:
				for (int i = 0; i < n; i++) {
					if ((f0 + i) % s.hold == 0) {
						s.held[0] = std::round(dl[i] * s.steps) / s.steps;
						s.held[1] = std::round(dr[i] * s.steps) / s.steps;
					}
					dl[i] = (float)s.held[0];
					dr[i] = (float)s.held[1];
				}
				break;
			case ChainStep::LIMIT: {
				double g = s.lim_g;
				for (int i = 0; i < n; i++) {
					double p = std::max(std::fabs((double)dl[i]), std::fabs((double)dr[i]));
					double need = p > s.ceiling ? s.ceiling / p : 1.0;
					g = need < g ? need : need - (need - g) * s.release_k;
					dl[i] = (float)(dl[i] * g);
					dr[i] = (float)(dr[i] * g);
				}
				s.lim_g = g;
				break;
			}
		}
	}

	float pl = 0.0f, pr = 0.0f;
	for (int i = 0; i < n; i++) {
		pl = std::max(pl, std::fabs(dl[i]));
		pr = std::max(pr, std::fabs(dr[i]));
	}
	out_peak_l = pl;
	out_peak_r = pr;
	std::copy(dl.begin(), dl.begin() + n, out_l);
	std::copy(dr.begin(), dr.begin() + n, out_r);
	frame = f1;
}

} // namespace ak
