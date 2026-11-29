// SPDX-License-Identifier: Apache-2.0
#pragma once

#include <godot_cpp/classes/audio_frame.hpp>
#include <godot_cpp/classes/audio_stream.hpp>
#include <godot_cpp/classes/audio_stream_playback_resampled.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

#include <cstdint>
#include <memory>
#include <mutex>
#include <vector>

namespace ak {

// One-shot hits (rendered stereo buffers) triggered to the sample, with choke
// groups: a hit in a group fades the group's ringing hits over the choke fade
// with AK.cut's ramp, (fade - k) / (fade + 1) for the k-th faded sample, so a
// live choke's tail is the bake's sample for sample (the bake's ramp ends where
// the next hit starts; live, it starts there). Nothing here allocates while
// rendering: voices and events are reserved up front, buffers change only from
// the main thread (under the caller's lock).
class HitSampler {
public:
	static constexpr double CHOKE_FADE_S = 0.003;  // AK.CHOKE_FADE_S
	static constexpr int MAX_VOICES = 128;         // the highest voice limit
	enum { E_TRIGGER, E_CHOKE, E_STOP };
	struct Event {
		int64_t frame;
		int64_t seq;
		int type;
		int buffer;
		int group;
		double gl, gr;
	};
	struct Buf {
		std::vector<float> l, r;
		int64_t frames = 0;
	};
	struct Voice {
		bool active = false;
		int buffer = -1;
		int group = 0;
		int64_t pos = 0;
		int64_t serial = 0;
		int fade_done = -1;  // samples of the fade done; -1: not fading
		double gl = 1.0, gr = 1.0;
	};

	int sr = 48000;
	int fade = 144;
	int limit = 32;
	int64_t frame = 0;
	std::vector<Buf> buffers;

	// Up to twice the limit sound while stolen hits fade.
	HitSampler() {
		voices.resize(2 * MAX_VOICES);
		events.reserve(256);
	}
	void set_rate(int rate);
	void queue(int64_t at, int type, int buffer, int group, double gl, double gr);
	// Adds n frames into out_l / out_r.
	void render(float *out_l, float *out_r, int n);
	// Stop the voices playing `buffer` at once (before it is removed).
	void kill_buffer(int buffer);
	void clear();
	int voice_count() const;
	int pending() const { return int(events.size() - ev_head); }

private:
	std::vector<Voice> voices;
	std::vector<Event> events;
	size_t ev_head = 0;
	int64_t seq = 0;
	int64_t serial = 0;
	void apply(const Event &e);
	void start(const Event &e);
	void choke(int group);
	void mix(float *out_l, float *out_r, int n);
};

} // namespace ak

namespace godot {

struct HitShared {
	std::mutex mutex;
	ak::HitSampler sampler;
	bool playing = false;
	// The last SCOPE_SIZE frames played, mono, for scopes and meters.
	static constexpr int SCOPE_SIZE = 8192;
	std::vector<float> scope = std::vector<float>(SCOPE_SIZE, 0.0f);
	int scope_pos = 0;
	void tap(const float *l, const float *r, int frames) {
		for (int i = 0; i < frames; i++) {
			scope[scope_pos] = 0.5f * (l[i] + r[i]);
			scope_pos = (scope_pos + 1) % SCOPE_SIZE;
		}
	}
};

// Rendered hits played live: an AudioStream for any AudioStreamPlayer (and
// bus). Register buffers once with add_buffer, then trigger them; a hit sounds
// at the next mix (or `delay_s` later), to the sample, with no lookahead.
// AKMidiRouter plays channel 10 through one.
class AKHitStream : public AudioStream {
	GDCLASS(AKHitStream, AudioStream)

	std::shared_ptr<HitShared> shared = std::make_shared<HitShared>();

	int64_t _at(double delay_s) const;

protected:
	static void _bind_methods();

public:
	Ref<AudioStreamPlayback> _instantiate_playback() const override;
	String _get_stream_name() const override { return "AKHitStream"; }
	double _get_length() const override { return 0.0; }
	bool _is_monophonic() const override { return true; }

	int add_buffer(const PackedFloat32Array &l, const PackedFloat32Array &r);
	void remove_buffer(int id);
	int buffer_count() const;
	void clear();

	// Start buffer `id` at `gain`, balanced by `pan` (-1..1, as AK's pan:
	// the far side turned down), after fading the ringing hits of
	// `choke_group` (0: none).
	void trigger(int id, double gain, double pan, int choke_group, double delay_s);
	// Fade the group's ringing hits.
	void choke(int group, double delay_s);
	// Silence everything at once (and drop pending hits).
	void stop_all();

	void set_voice_limit(int n);
	int get_voice_limit() const;
	void set_sample_rate(int rate);
	int get_sample_rate() const;
	int fade_frames() const;

	int voice_count() const;
	int pending_count() const;
	int64_t get_frame() const;
	void set_playing(bool p);
	bool is_playing_now() const;
	// Render `frames` here, exactly as playback would: [l, r].
	Array render_offline(int frames);
	// The last `frames` frames played (up to 8192), mono, oldest first.
	PackedFloat32Array get_recent(int frames) const;
};

class AKHitPlayback : public AudioStreamPlaybackResampled {
	GDCLASS(AKHitPlayback, AudioStreamPlaybackResampled)

	std::shared_ptr<HitShared> shared;
	std::vector<float> tl, tr;

protected:
	static void _bind_methods() {}

public:
	void set_shared(std::shared_ptr<HitShared> s) { shared = s; }
	void _start(double from_pos) override;
	void _stop() override;
	bool _is_playing() const override;
	double _get_playback_position() const override;
	int32_t _mix_resampled(AudioFrame *dst, int32_t frames) override;
	float _get_stream_sampling_rate() const override;
};

} // namespace godot
