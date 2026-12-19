// Run the real output loop with a scripted SPU and capture writes to ALSA's null PCM.
#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include "frontend.h"

namespace bananads {
struct AudioFixture {
    int frames = 2048;
    double skew = 1.0;    // the last skew set_audio_skew gave: the SPU resampler's rate in the scripted fast-forward
    double speed = 1.0;   // the game's speed against full speed (1: 60 frames a second)
    double frac = 0.0;    // production left over from the last chunk (whole samples only)
    bool produce = false; // the write wrapper adds what the SPU makes per chunk (see __wrap_snd_pcm_writei)

    int audio_backlog() const { return frames; }
    int audio(int16_t* out, int requested) {
        const int count = std::min(frames, requested);
        for (int i = 0; i < count; ++i) {
            out[2 * i] = 12000;
            out[2 * i + 1] = -6000;
        }
        frames -= count;
        return count;
    }
    void set_audio_skew(double s) { skew = s; }
    Mic& mic();
};
}

#define Emu AudioFixture
#include "alsa.cpp"
#undef Emu

void melonDS::Platform::Log(LogLevel, const char*, ...) {}

static constexpr int kChunk = 256;
static constexpr int kMenuChunk = 32;
static constexpr int kResumeChunk = 34;
static constexpr int kChunks = 42;
static constexpr int kMaxChunks = 220;
static constexpr int kRing = 2048;  // the SPU's ring (SPU::InitOutput: 48 kHz, 2048 stereo frames)
static bananads::Alsa* output;
static int written;
static int stop_at = kChunks;
static std::array<std::array<int16_t, kChunk * 2>, kMaxChunks> samples;
static std::array<double, kMaxChunks> skew_at{};  // the skew in effect when chunk k went out
static std::array<int, kMaxChunks> tempo_at{};    // the stretch's tempo x1000 when chunk k went out
static std::array<int, kMaxChunks> ring_at{};     // the SPU ring before chunk k was written
static double max_ring;
static int drops;
// The scripted frontend's calls for run_ff (chunk numbers, checked in the write wrapper after each chunk)
static int g_ff_on = -1, g_ff_off = -1, g_speed_at = -1, g_speed2_at = -1, g_ff2_at = -1;
static int g_mute_at = -1, g_unmute_at = -1, g_ff_speed = 0, g_ff_speed2 = 0;
static int g_rate_at = -1;  // chunk from which the scripted frontend feeds the speed it measures (alsa_ff_rate)
static double g_speed = 1.0, g_speed2 = 1.0;

extern "C" int __wrap_clock_gettime(clockid_t, timespec* now) {
    now->tv_sec = 1;
    now->tv_nsec = written * 5333333;
    return 0;
}

extern "C" int __wrap_snd_pcm_delay(snd_pcm_t*, snd_pcm_sframes_t* frames) {
    *frames = 0;
    return 0;
}

extern "C" snd_pcm_sframes_t __wrap_snd_pcm_writei(snd_pcm_t*, const void* data, snd_pcm_uframes_t frames) {
    assert(frames == kChunk);
    assert(written < kMaxChunks);
    std::copy_n(static_cast<const int16_t*>(data), frames * 2, samples[written].begin());
    if (output->emu->produce) {
        skew_at[written] = output->emu->skew;
        tempo_at[written] = bananads::g_audio_tempo.load();
        ring_at[written] = output->emu->frames;
    }
    ++written;
    if (!output->emu->produce) {
        if (written == kMenuChunk) bananads::alsa_ui_play(output, 0);
        if (written == kResumeChunk) output->emu->frames = 4096;
    } else {
        // the chunk just written took 5.333 ms: the scripted frontend's changes, then what the SPU made in that time
        // (48000 * speed / skew a second), kept in the SPU's ring of kRing frames (over it: the oldest are dropped)
        if (written == g_speed_at) output->emu->speed = g_speed;
        if (written == g_ff_on) bananads::alsa_ff(output, g_ff_speed);
        if (written == g_speed2_at) output->emu->speed = g_speed2;
        if (written == g_ff2_at) bananads::alsa_ff(output, g_ff_speed2);
        if (written == g_mute_at) bananads::alsa_mute(output, true);
        if (written == g_unmute_at) bananads::alsa_mute(output, false);
        if (written == g_ff_off) {
            output->emu->speed = 1.0;
            bananads::alsa_ff(output, 0);
        }
        if (g_rate_at >= 0 && written >= g_rate_at && written < g_ff_off)
            bananads::alsa_ff_rate(output, output->emu->speed);
        const double made = output->emu->frac + 48000.0 * output->emu->speed * 0.005333333 / output->emu->skew;
        const int add = (int)std::floor(made);
        output->emu->frac = made - add;
        output->emu->frames += add;
        if (output->emu->frames > kRing) {  // the SPU's ring drops its oldest: the test counts it as a loss
            drops += output->emu->frames - kRing;
            output->emu->frames = kRing;
        }
        max_ring = std::max(max_ring, (double)output->emu->frames);
    }
    if (written == stop_at) output->run = false;
    return frames;
}

static bool run(bool servo, bool stretch) {
    bananads::AudioFixture emu;
    bananads::Alsa alsa{};
    alsa.emu = &emu;
    alsa.out_dev = "null";
    alsa.latency_us = 30000;
    alsa.servo = servo;
    alsa.stretch = stretch;
    alsa.servo_target = 768;
    alsa.first_prime = 1024;
    const int16_t menu[] = {1234, -2345};
    bananads::alsa_ui_load(&alsa, 0, menu, 1, 48000, 2);
    output = &alsa;
    written = 0;
    stop_at = kChunks;
    bananads::out_thread(&alsa);
    assert(written == kChunks);

    const auto at = [](int chunk, int frame, int channel) {
        return samples[chunk][2 * frame + channel];
    };
    const bool starts = at(2, 0, 0) == 12000 && at(2, 0, 1) == -6000;
    const bool bridges_gap = at(9, 0, 0) == 12000 && at(9, 0, 1) == -6000;
    const bool ramps_out = std::any_of(samples.begin() + 14, samples.begin() + 18, [](const auto& chunk) {
        return chunk[0] > 11900 && chunk[1] < -5950 &&
               chunk[240] > 5900 && chunk[240] < 6100 && chunk[241] > -3050 && chunk[241] < -2950 &&
               chunk[510] == 0 && chunk[511] == 0;
    });
    const bool silent = std::all_of(samples[kMenuChunk - 1].begin(), samples[kMenuChunk - 1].end(),
                                    [](int16_t v) { return v == 0; });
    const bool menu_only = at(kMenuChunk, 0, 0) == menu[0] && at(kMenuChunk, 0, 1) == menu[1] &&
                           at(kMenuChunk, 1, 0) == 0 && at(kMenuChunk, 1, 1) == 0;
    const bool resumed = at(kChunks - 1, 0, 0) == 12000 && at(kChunks - 1, 0, 1) == -6000;
    const auto& first = samples[kResumeChunk];
    const bool ramps_in = std::abs(first[0]) < 100 && first[2 * (kChunk - 1)] == 12000;
    std::fprintf(stderr, "servo=%d stretch=%d: starts=%d short-gap=%d ramp-out=%d silent=%d menu-only=%d resumed=%d ramp-in=%d\n",
                 servo, stretch, starts, bridges_gap, ramps_out, silent, menu_only, resumed, ramps_in);
    return starts && bridges_gap && ramps_out && silent && menu_only && resumed && ramps_in;
}

// The fast-forward scripts (kms.ff_sound on): the fake SPU makes 48000 * speed / skew samples a second, so the
// loop's skew and the ring say whether the sound keeps up with a game running at speed times full speed.
struct FfScript {
    int ff_on = -1, ff_off = -1, speed_at = -1, speed2_at = -1, ff2_at = -1, mute_at = -1, unmute_at = -1;
    int ff_speed = 0, ff_speed2 = 0, stop = 140, preload = 1024, target = 768, first = 1024;
    int rate_at = -1;  // chunk where the frontend starts feeding its measured speed (-1: with ff_on)
    bool servo = true, stretch = true;
    double speed = 1.0, speed2 = 1.0;
};

static void run_ff(const FfScript& sc) {
    bananads::AudioFixture emu;
    emu.frames = sc.preload;
    emu.produce = true;
    bananads::Alsa alsa{};
    alsa.emu = &emu;
    alsa.out_dev = "null";
    alsa.latency_us = 30000;
    alsa.servo = sc.servo;
    alsa.stretch = sc.stretch;
    alsa.servo_target = sc.target;
    alsa.first_prime = sc.first;
    output = &alsa;
    written = 0;
    stop_at = sc.stop;
    drops = 0;
    max_ring = 0.0;
    skew_at.fill(0.0);
    tempo_at.fill(0);
    ring_at.fill(0);
    for (auto& c : samples) c.fill(0);
    g_ff_on = sc.ff_on; g_ff_off = sc.ff_off; g_speed_at = sc.speed_at; g_speed2_at = sc.speed2_at;
    g_ff2_at = sc.ff2_at; g_mute_at = sc.mute_at; g_unmute_at = sc.unmute_at;
    g_rate_at = sc.rate_at >= 0 ? sc.rate_at : sc.ff_on;
    g_ff_speed = sc.ff_speed; g_ff_speed2 = sc.ff_speed2;
    g_speed = sc.speed; g_speed2 = sc.speed2;
    bananads::out_thread(&alsa);
    assert(written == sc.stop);
}

static bool skew_in(int from, int to, double lo, double hi) {
    for (int k = from; k < to; k++)
        if (!(skew_at[k] >= lo && skew_at[k] <= hi)) return false;
    return true;
}

static double skew_min(int from, int to) {
    double v = 1e9;
    for (int k = from; k < to; k++) v = std::min(v, skew_at[k]);
    return v;
}

static double skew_max(int from, int to) {
    double v = -1e9;
    for (int k = from; k < to; k++) v = std::max(v, skew_at[k]);
    return v;
}

static bool constant_span(int from, int to) {
    for (int k = from; k < to; k++)
        for (int i = 0; i < kChunk * 2; i++)
            if (samples[k][i] != (i % 2 == 0 ? 12000 : -6000)) return false;
    return true;
}

static bool silent_span(int from, int to) {
    for (int k = from; k < to; k++)
        for (int i = 0; i < kChunk * 2; i++)
            if (samples[k][i] != 0) return false;
    return true;
}

static bool tempo_in(int from, int to, double lo, double hi) {
    for (int k = from; k < to; k++)
        if (!(tempo_at[k] * 1e-3 >= lo && tempo_at[k] * 1e-3 <= hi)) return false;
    return true;
}

static double tempo_min(int from, int to) {
    double v = 1e9;
    for (int k = from; k < to; k++) v = std::min(v, tempo_at[k] * 1e-3);
    return v;
}

static double tempo_max(int from, int to) {
    double v = -1e9;
    for (int k = from; k < to; k++) v = std::max(v, tempo_at[k] * 1e-3);
    return v;
}

// 4x (the new menu choice): the sound plays on at the game's speed with its pitch kept (the resampler stays at
// 1x, the stretch's tempo is 4), it never fades, and when fast-forward ends the tempo is back at 1 at once
static bool ff_fixed_4x() {
    FfScript sc;
    sc.speed_at = 40; sc.speed = 4.0; sc.ff_on = 40; sc.ff_speed = 4;
    sc.ff_off = 110; sc.stop = 140;
    run_ff(sc);
    const bool before = skew_in(30, 40, 0.994, 1.006);
    const bool pitch = skew_in(55, 110, 0.994, 1.006);
    const bool tempo_ok = tempo_in(55, 110, 3.80, 4.20);
    const bool sound = constant_span(45, 140);
    const bool after_skew = skew_in(112, 140, 0.994, 1.006);
    const bool after_tempo = tempo_in(112, 140, 0.98, 1.02);
    const bool ring_ok = drops == 0 && max_ring < 0.75 * kRing;
    const bool ok = before && pitch && tempo_ok && sound && after_skew && after_tempo && ring_ok;
    std::fprintf(stderr, "ff 4x: before=%d skew@ff %.3f..%.3f tempo@ff %.2f..%.2f after=%d/%d sound=%d ring max=%.0f drops=%d -> %s\n",
                 before, skew_min(55, 110), skew_max(55, 110), tempo_min(55, 110), tempo_max(55, 110),
                 after_skew, after_tempo, sound, max_ring, drops, ok ? "ok" : "FAIL");
    return ok;
}

// The same at BananaDS's own buffer sizes (audio.servo_target 2880, audio.first_prime 2 = 5760 frames, the sound
// primed while silence goes out) over a longer run
static bool ff_4x_default_buffer() {
    FfScript sc;
    sc.target = 2880; sc.first = 5760;
    sc.speed_at = 80; sc.speed = 4.0; sc.ff_on = 80; sc.ff_speed = 4;
    sc.ff_off = 150; sc.stop = 190;
    run_ff(sc);
    const bool pitch = skew_in(95, 150, 0.994, 1.006);
    const bool tempo_ok = tempo_in(95, 150, 3.80, 4.25);
    const bool sound = constant_span(85, 190);
    const bool after_skew = skew_in(152, 190, 0.994, 1.006);
    const bool after_tempo = tempo_in(152, 190, 0.98, 1.02);
    const bool ring_ok = drops == 0 && max_ring < 0.75 * kRing;
    const bool ok = pitch && tempo_ok && sound && after_skew && after_tempo && ring_ok;
    std::fprintf(stderr, "ff 4x default buffers: skew@ff %.3f..%.3f tempo@ff %.2f..%.2f after=%d/%d sound=%d ring max=%.0f drops=%d -> %s\n",
                 skew_min(95, 150), skew_max(95, 150), tempo_min(95, 150), tempo_max(95, 150),
                 after_skew, after_tempo, sound, max_ring, drops, ok ? "ok" : "FAIL");
    return ok;
}

// Max (99): the real speed is what the game manages (3.8x, then a scene drops it to 2.2x); the tempo follows it
// with the pitch kept, and is back at 1 when fast-forward ends
static bool ff_max_tracks() {
    FfScript sc;
    sc.speed_at = 40; sc.speed = 3.8; sc.ff_on = 40; sc.ff_speed = 99;
    sc.speed2_at = 100; sc.speed2 = 2.2;
    sc.ff_off = 160; sc.stop = 190;
    run_ff(sc);
    const bool before = skew_in(30, 40, 0.994, 1.006);
    const bool pitch = skew_in(55, 160, 0.994, 1.006);
    const bool fast = tempo_in(62, 100, 3.50, 4.00);
    const bool slower = tempo_in(105, 160, 2.10, 2.35);
    const bool after_skew = skew_in(163, 190, 0.994, 1.006);
    const bool after_tempo = tempo_in(163, 190, 0.98, 1.02);
    const bool sound = constant_span(45, 190);
    const bool ring_ok = drops == 0 && max_ring < 0.75 * kRing;
    const bool ok = before && pitch && fast && slower && after_skew && after_tempo && sound && ring_ok;
    std::fprintf(stderr, "ff max: before=%d skew %.3f..%.3f tempo@3.8 %.2f..%.2f tempo@2.2 %.2f..%.2f after=%d/%d sound=%d ring max=%.0f drops=%d -> %s\n",
                 before, skew_min(55, 160), skew_max(55, 160), tempo_min(62, 100), tempo_max(62, 100),
                 tempo_min(105, 160), tempo_max(105, 160), after_skew, after_tempo, sound, max_ring, drops,
                 ok ? "ok" : "FAIL");
    return ok;
}

// Max when the CPU is so loaded that emulation itself runs slower than full speed (0.7x): the sound follows at
// 0.7, slower but at its own pitch, not stalled or dropped
static bool ff_max_slow() {
    FfScript sc;
    sc.speed_at = 40; sc.speed = 0.7; sc.ff_on = 40; sc.ff_speed = 99;
    sc.ff_off = 120; sc.stop = 150;
    run_ff(sc);
    const bool pitch = skew_in(55, 120, 0.994, 1.006);
    const bool tempo_ok = tempo_in(60, 120, 0.65, 0.75);
    const bool sound = constant_span(45, 150);
    const bool after_tempo = tempo_in(122, 150, 0.98, 1.02);
    const bool ring_ok = drops == 0 && max_ring < 0.75 * kRing;
    const bool ok = pitch && tempo_ok && sound && after_tempo && ring_ok;
    std::fprintf(stderr, "ff max slow: skew %.3f..%.3f tempo %.2f..%.2f after=%d sound=%d ring max=%.0f drops=%d -> %s\n",
                 skew_min(55, 120), skew_max(55, 120), tempo_min(60, 120), tempo_max(60, 120), after_tempo, sound,
                 max_ring, drops, ok ? "ok" : "FAIL");
    return ok;
}

// Until the frontend reports the speed it measures (a frame or two in), the tempo stays 1: no guess that could
// speed the sound up wrongly; once it arrives the tempo is the speed (snapped to 3x) with the pitch kept
static bool ff_waits_for_rate() {
    FfScript sc;
    sc.speed_at = 40; sc.speed = 3.0; sc.ff_on = 40; sc.ff_speed = 3; sc.rate_at = 46;
    sc.ff_off = 100; sc.stop = 130;
    run_ff(sc);
    const bool waiting = tempo_in(41, 46, 0.98, 1.02);
    const bool tracking = tempo_in(55, 100, 2.80, 3.30);
    const bool pitch = skew_in(30, 100, 0.994, 1.006);
    const bool sound = constant_span(30, 130);
    const bool after = tempo_in(102, 130, 0.98, 1.02);
    const bool ring_ok = drops == 0 && max_ring < 0.95 * kRing;  // (a few frames unmeasured: the ring takes them)
    const bool ok = waiting && tracking && pitch && sound && after && ring_ok;
    std::fprintf(stderr, "ff waits for rate: waiting=%d tempo@ff %.2f..%.2f pitch=%d sound=%d after=%d ring max=%.0f drops=%d -> %s\n",
                 waiting, tempo_min(55, 100), tempo_max(55, 100), pitch, sound, after, max_ring, drops,
                 ok ? "ok" : "FAIL");
    return ok;
}

// audio.stretch off (the old way: the resampler's skew is multiplied by the speed, so the pitch follows it)
static bool ff_no_stretch() {
    FfScript sc;
    sc.servo = true; sc.stretch = false;
    sc.speed_at = 40; sc.speed = 4.0; sc.ff_on = 40; sc.ff_speed = 4;
    sc.ff_off = 110; sc.stop = 140;
    run_ff(sc);
    const bool during = skew_in(55, 110, 3.80, 4.15);
    const bool tempo_flat = tempo_in(40, 140, 0.98, 1.02);
    const bool sound = constant_span(40, 140);
    const bool after = skew_in(112, 140, 0.80, 1.04);
    const bool ring_ok = drops == 0 && max_ring < 0.95 * kRing;
    const bool ok = during && tempo_flat && sound && after && ring_ok;
    std::fprintf(stderr, "ff 4x stretch=off: skew@ff %.3f..%.3f tempo flat=%d after=%d sound=%d ring max=%.0f drops=%d -> %s\n",
                 skew_min(55, 110), skew_max(55, 110), tempo_flat, after, sound, max_ring, drops,
                 ok ? "ok" : "FAIL");
    return ok;
}

// audio.servo off too: the skew is fast-forward's speed alone
static bool ff_no_servo() {
    FfScript sc;
    sc.servo = false; sc.stretch = false;
    sc.speed_at = 30; sc.speed = 4.0; sc.ff_on = 30; sc.ff_speed = 4;
    sc.ff_off = 80; sc.stop = 110;
    run_ff(sc);
    const bool during = skew_in(40, 80, 3.99, 4.01);
    const bool sound = constant_span(0, 110);
    const bool after = skew_in(82, 110, 0.999, 1.001);
    const bool ring_ok = drops == 0 && max_ring < 0.95 * kRing;
    const bool ok = during && sound && after && ring_ok;
    std::fprintf(stderr, "ff 4x servo=off: skew@ff %.3f..%.3f after=%d sound=%d ring max=%.0f drops=%d -> %s\n",
                 skew_min(40, 80), skew_max(40, 80), after, sound, max_ring, drops, ok ? "ok" : "FAIL");
    return ok;
}

// kms.ff_mute on: the game's sound still fades out while fast-forwarding (and the tempo goes back to 1), and
// comes back from a refill as before
static bool ff_muted() {
    FfScript sc;
    sc.speed_at = 30; sc.speed = 3.0; sc.ff_on = 30; sc.ff_speed = 3;
    sc.mute_at = 70; sc.unmute_at = 80; sc.ff_off = 80; sc.stop = 120;
    run_ff(sc);
    const bool sound_before = constant_span(40, 70);
    const bool faded = silent_span(73, 79);
    const bool quiet_tempo = tempo_in(72, 80, 0.98, 1.02);
    const bool back = constant_span(95, 120);
    const bool ok = sound_before && faded && quiet_tempo && back;
    std::fprintf(stderr, "ff muted: sound-before=%d silent=%d tempo-1=%d back=%d -> %s\n",
                 sound_before, faded, quiet_tempo, back, ok ? "ok" : "FAIL");
    return ok;
}

int main() {
    const bool direct = run(false, false);
    const bool rate = run(true, false);
    const bool stretch = run(true, true);
    const bool f4 = ff_fixed_4x();
    const bool f4d = ff_4x_default_buffer();
    const bool fmax = ff_max_tracks();
    const bool fslow = ff_max_slow();
    const bool fwait = ff_waits_for_rate();
    const bool fns = ff_no_stretch();
    const bool fnv = ff_no_servo();
    const bool fmute = ff_muted();
    return direct && rate && stretch && f4 && f4d && fmax && fslow && fwait && fns && fnv && fmute ? 0 : 1;
}
