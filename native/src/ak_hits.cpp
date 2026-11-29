// SPDX-License-Identifier: Apache-2.0
#include "ak_hits.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>

using namespace godot;

// ------------------------------------------------------------------ sampler

void ak::HitSampler::set_rate(int rate) {
	sr = std::max(1, rate);
	fade = std::max(1, (int)std::llround(CHOKE_FADE_S * sr));
}

void ak::HitSampler::queue(int64_t at, int type, int buffer, int group, double gl, double gr) {
	// Drop what's been applied before inserting, so the vector stays short.
	if (ev_head > 0) {
		events.erase(events.begin(), events.begin() + std::min(ev_head, events.size()));
		ev_head = 0;
	}
	Event e{ at, seq++, type, buffer, group, gl, gr };
	size_t i = events.size();
	while (i > 0 && events[i - 1].frame > at) {
		i--;
	}
	events.insert(events.begin() + i, e);
}

int ak::HitSampler::voice_count() const {
	int n = 0;
	for (const Voice &v : voices) {
		n += v.active ? 1 : 0;
	}
	return n;
}

void ak::HitSampler::kill_buffer(int buffer) {
	for (Voice &v : voices) {
		if (v.active && v.buffer == buffer) {
			v.active = false;
		}
	}
}

void ak::HitSampler::clear() {
	for (Voice &v : voices) {
		v.active = false;
	}
	events.clear();
	ev_head = 0;
}

void ak::HitSampler::choke(int group) {
	if (group == 0) {
		return;
	}
	for (Voice &v : voices) {
		if (v.active && v.group == group && v.fade_done < 0) {
			v.fade_done = 0;
		}
	}
}

void ak::HitSampler::start(const Event &e) {
	if (e.buffer < 0 || e.buffer >= (int)buffers.size() || buffers[e.buffer].frames == 0) {
		return;
	}
	choke(e.group);
	// Past the limit, the oldest hit still ringing fades out (as a choke does) to make room.
	int ringing = 0;
	Voice *oldest = nullptr;
	for (Voice &v : voices) {
		if (v.active && v.fade_done < 0) {
			ringing++;
			if (oldest == nullptr || v.serial < oldest->serial) {
				oldest = &v;
			}
		}
	}
	if (ringing >= limit && oldest != nullptr) {
		oldest->fade_done = 0;
	}
	// A free slot; with none (every slot sounding or fading), the oldest fading hit, then the oldest.
	Voice *slot = nullptr;
	for (Voice &v : voices) {
		if (!v.active) {
			slot = &v;
			break;
		}
	}
	if (slot == nullptr) {
		for (Voice &v : voices) {
			const bool better = slot == nullptr || (v.fade_done >= 0) > (slot->fade_done >= 0) ||
					((v.fade_done >= 0) == (slot->fade_done >= 0) && v.serial < slot->serial);
			if (better) {
				slot = &v;
			}
		}
	}
	slot->active = true;
	slot->buffer = e.buffer;
	slot->group = e.group;
	slot->pos = 0;
	slot->serial = ++serial;
	slot->fade_done = -1;
	slot->gl = e.gl;
	slot->gr = e.gr;
}

void ak::HitSampler::apply(const Event &e) {
	switch (e.type) {
		case E_TRIGGER:
			start(e);
			break;
		case E_CHOKE:
			choke(e.group);
			break;
		case E_STOP:
			for (Voice &v : voices) {
				v.active = false;
			}
			break;
	}
}

void ak::HitSampler::mix(float *out_l, float *out_r, int n) {
	for (Voice &v : voices) {
		if (!v.active) {
			continue;
		}
		const Buf &b = buffers[v.buffer];
		int m = (int)std::min<int64_t>(n, b.frames - v.pos);
		const float *l = b.l.data() + v.pos;
		const float *r = b.r.data() + v.pos;
		if (v.fade_done < 0) {
			for (int k = 0; k < m; k++) {
				out_l[k] += (float)(l[k] * v.gl);
				out_r[k] += (float)(r[k] * v.gr);
			}
		} else {
			// AK.cut's ramp: (fade - j) / (fade + 1) for the j-th sample of the fade.
			m = std::min(m, fade - v.fade_done);
			const double den = double(fade + 1);
			for (int k = 0; k < m; k++) {
				const double g = double(fade - v.fade_done - k) / den;
				out_l[k] += (float)(l[k] * g * v.gl);
				out_r[k] += (float)(r[k] * g * v.gr);
			}
			v.fade_done += m;
		}
		v.pos += m;
		if (v.pos >= b.frames || (v.fade_done >= 0 && v.fade_done >= fade)) {
			v.active = false;
		}
	}
}

void ak::HitSampler::render(float *out_l, float *out_r, int n) {
	int i = 0;
	while (i < n) {
		while (ev_head < events.size() && events[ev_head].frame <= frame) {
			const Event e = events[ev_head++];
			apply(e);
		}
		int seg = n - i;
		if (ev_head < events.size()) {
			seg = (int)std::min<int64_t>(seg, events[ev_head].frame - frame);
		}
		mix(out_l + i, out_r + i, seg);
		i += seg;
		frame += seg;
	}
	if (ev_head == events.size()) {
		events.clear();
		ev_head = 0;
	}
}

// ------------------------------------------------------------------ stream

void AKHitStream::_bind_methods() {
	ClassDB::bind_method(D_METHOD("add_buffer", "left", "right"), &AKHitStream::add_buffer);
	ClassDB::bind_method(D_METHOD("remove_buffer", "id"), &AKHitStream::remove_buffer);
	ClassDB::bind_method(D_METHOD("buffer_count"), &AKHitStream::buffer_count);
	ClassDB::bind_method(D_METHOD("clear"), &AKHitStream::clear);
	ClassDB::bind_method(D_METHOD("trigger", "id", "gain", "pan", "choke_group", "delay_s"), &AKHitStream::trigger,
			DEFVAL(1.0), DEFVAL(0.0), DEFVAL(0), DEFVAL(0.0));
	ClassDB::bind_method(D_METHOD("choke", "group", "delay_s"), &AKHitStream::choke, DEFVAL(0.0));
	ClassDB::bind_method(D_METHOD("stop_all"), &AKHitStream::stop_all);
	ClassDB::bind_method(D_METHOD("set_voice_limit", "voices"), &AKHitStream::set_voice_limit);
	ClassDB::bind_method(D_METHOD("get_voice_limit"), &AKHitStream::get_voice_limit);
	ClassDB::bind_method(D_METHOD("set_sample_rate", "rate"), &AKHitStream::set_sample_rate);
	ClassDB::bind_method(D_METHOD("get_sample_rate"), &AKHitStream::get_sample_rate);
	ClassDB::bind_method(D_METHOD("fade_frames"), &AKHitStream::fade_frames);
	ClassDB::bind_method(D_METHOD("voice_count"), &AKHitStream::voice_count);
	ClassDB::bind_method(D_METHOD("pending_count"), &AKHitStream::pending_count);
	ClassDB::bind_method(D_METHOD("get_frame"), &AKHitStream::get_frame);
	ClassDB::bind_method(D_METHOD("set_playing", "playing"), &AKHitStream::set_playing);
	ClassDB::bind_method(D_METHOD("is_playing_now"), &AKHitStream::is_playing_now);
	ClassDB::bind_method(D_METHOD("render_offline", "frames"), &AKHitStream::render_offline);
	ClassDB::bind_method(D_METHOD("get_recent", "frames"), &AKHitStream::get_recent);
	ADD_PROPERTY(PropertyInfo(Variant::INT, "voice_limit", PROPERTY_HINT_RANGE, "1,128"), "set_voice_limit", "get_voice_limit");
	ADD_PROPERTY(PropertyInfo(Variant::INT, "sample_rate", PROPERTY_HINT_RANGE, "8000,192000"), "set_sample_rate", "get_sample_rate");
}

Ref<AudioStreamPlayback> AKHitStream::_instantiate_playback() const {
	Ref<AKHitPlayback> p;
	p.instantiate();
	p->set_shared(shared);
	return p;
}

int64_t AKHitStream::_at(double delay_s) const {
	return shared->sampler.frame + std::max<int64_t>(0, (int64_t)std::llround(delay_s * shared->sampler.sr));
}

int AKHitStream::add_buffer(const PackedFloat32Array &l, const PackedFloat32Array &r) {
	// Copy outside the lock; only the move into the list waits for the audio thread.
	ak::HitSampler::Buf b;
	b.frames = std::min(l.size(), r.size() > 0 ? r.size() : l.size());
	b.l.assign(l.ptr(), l.ptr() + b.frames);
	if (r.size() > 0) {
		b.r.assign(r.ptr(), r.ptr() + b.frames);
	} else {
		b.r = b.l;
	}
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->sampler.buffers.push_back(std::move(b));
	return (int)shared->sampler.buffers.size() - 1;
}

void AKHitStream::remove_buffer(int id) {
	ak::HitSampler::Buf dead;
	{
		std::lock_guard<std::mutex> g(shared->mutex);
		if (id < 0 || id >= (int)shared->sampler.buffers.size()) {
			return;
		}
		shared->sampler.kill_buffer(id);
		// Freed here, after the lock, never on the audio thread; the id stays taken.
		std::swap(dead, shared->sampler.buffers[id]);
	}
}

int AKHitStream::buffer_count() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return (int)shared->sampler.buffers.size();
}

void AKHitStream::clear() {
	std::vector<ak::HitSampler::Buf> dead;
	{
		std::lock_guard<std::mutex> g(shared->mutex);
		shared->sampler.clear();
		std::swap(dead, shared->sampler.buffers);
	}
}

void AKHitStream::trigger(int id, double gain, double pan, int choke_group, double delay_s) {
	pan = std::clamp(pan, -1.0, 1.0);
	const double gl = gain * (pan > 0.0 ? 1.0 - pan : 1.0);
	const double gr = gain * (pan < 0.0 ? 1.0 + pan : 1.0);
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->sampler.queue(_at(delay_s), ak::HitSampler::E_TRIGGER, id, choke_group, gl, gr);
}

void AKHitStream::choke(int group, double delay_s) {
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->sampler.queue(_at(delay_s), ak::HitSampler::E_CHOKE, -1, group, 0.0, 0.0);
}

void AKHitStream::stop_all() {
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->sampler.clear();
}

void AKHitStream::set_voice_limit(int n) {
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->sampler.limit = std::clamp(n, 1, ak::HitSampler::MAX_VOICES);
}

int AKHitStream::get_voice_limit() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->sampler.limit;
}

void AKHitStream::set_sample_rate(int rate) {
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->sampler.set_rate(rate);
	emit_changed();
}

int AKHitStream::get_sample_rate() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->sampler.sr;
}

int AKHitStream::fade_frames() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->sampler.fade;
}

int AKHitStream::voice_count() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->sampler.voice_count();
}

int AKHitStream::pending_count() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->sampler.pending();
}

int64_t AKHitStream::get_frame() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->sampler.frame;
}

void AKHitStream::set_playing(bool p) {
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->playing = p;
}

bool AKHitStream::is_playing_now() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->playing;
}

Array AKHitStream::render_offline(int frames) {
	PackedFloat32Array l, r;
	l.resize(std::max(0, frames));
	r.resize(std::max(0, frames));
	l.fill(0.0f);
	r.fill(0.0f);
	{
		std::lock_guard<std::mutex> g(shared->mutex);
		shared->sampler.render(l.ptrw(), r.ptrw(), std::max(0, frames));
		shared->tap(l.ptr(), r.ptr(), std::max(0, frames));
	}
	Array res;
	res.push_back(l);
	res.push_back(r);
	return res;
}

PackedFloat32Array AKHitStream::get_recent(int frames) const {
	const int n = std::max(0, std::min(frames, HitShared::SCOPE_SIZE));
	PackedFloat32Array out;
	out.resize(n);
	std::lock_guard<std::mutex> g(shared->mutex);
	int p = (shared->scope_pos - n + HitShared::SCOPE_SIZE) % HitShared::SCOPE_SIZE;
	float *w = out.ptrw();
	for (int i = 0; i < n; i++) {
		w[i] = shared->scope[p];
		p = (p + 1) % HitShared::SCOPE_SIZE;
	}
	return out;
}

// ------------------------------------------------------------------ playback

void AKHitPlayback::_start(double from_pos) {
	{
		std::lock_guard<std::mutex> g(shared->mutex);
		shared->playing = true;
	}
	begin_resample();
}

void AKHitPlayback::_stop() {
	std::lock_guard<std::mutex> g(shared->mutex);
	shared->playing = false;
}

bool AKHitPlayback::_is_playing() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return shared->playing;
}

double AKHitPlayback::_get_playback_position() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return double(shared->sampler.frame) / shared->sampler.sr;
}

int32_t AKHitPlayback::_mix_resampled(AudioFrame *dst, int32_t frames) {
	if ((int)tl.size() < frames) {
		tl.resize(frames);
		tr.resize(frames);
	}
	std::fill(tl.begin(), tl.begin() + frames, 0.0f);
	std::fill(tr.begin(), tr.begin() + frames, 0.0f);
	{
		std::lock_guard<std::mutex> g(shared->mutex);
		if (shared->playing) {
			shared->sampler.render(tl.data(), tr.data(), frames);
		}
		shared->tap(tl.data(), tr.data(), frames);
	}
	for (int i = 0; i < frames; i++) {
		dst[i].left = tl[i];
		dst[i].right = tr[i];
	}
	return frames;
}

float AKHitPlayback::_get_stream_sampling_rate() const {
	std::lock_guard<std::mutex> g(shared->mutex);
	return (float)shared->sampler.sr;
}
