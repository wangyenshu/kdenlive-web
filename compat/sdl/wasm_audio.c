#include "SDL2/SDL.h"
#include <emscripten.h>
#include <emscripten/threading.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define SLOTS 8
#define RING_FRAMES 8192 /* power of two */
#define MAX_CHANNELS 8

/* The first four words are shared with the AudioWorklet. Their order must match the JavaScript code below. */
typedef struct {
    _Atomic int32_t read, write, heartbeat, generation;
    _Atomic int paused, running, used;
    float *ring;
    SDL_AudioSpec spec;
    pthread_t feeder;
} device;
static device devices[SLOTS];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

static void js_open(int ctl, int ring, int frames, int channels, int freq, int generation)
{
    MAIN_THREAD_ASYNC_EM_ASM(({
        const [ctl, ring, frames, channels, freq, gen] = [$0, $1, $2, $3, $4, $5];
        const A = Module.wasmAudio || (Module.wasmAudio = { ctx: {}, code: `
            registerProcessor('mlt-ring', class extends AudioWorkletProcessor {
              constructor(o) { super(); const p = o.processorOptions; Object.assign(this, p);
                this.c = new Int32Array(p.buffer, p.ctl, 4); this.r = new Float32Array(p.buffer, p.ring, p.frames * p.channels); }
              process(_, outs) {
                const c = this.c, out = outs[0], n = out[0].length, ch = this.channels, mask = this.frames - 1;
                if (Atomics.load(c, 3) !== this.gen) return false;
                Atomics.add(c, 2, 1);
                const rd = Atomics.load(c, 0), avail = (Atomics.load(c, 1) - rd) | 0, m = Math.min(n, avail);
                for (let i = 0; i < m; i++) { const f = ((rd + i) & mask) * ch;
                  for (let k = 0; k < out.length; k++) out[k][i] = this.r[f + (k < ch ? k : ch - 1)]; }
                if (m > 0) Atomics.store(c, 0, (rd + m) | 0);
                return true;
              } });` });
        let e = A.ctx[freq];
        if (!e) {
            const ctx = new AudioContext({ sampleRate: freq, latencyHint: 'interactive' });
            const url = URL.createObjectURL(new Blob([A.code], { type: 'text/javascript' }));
            e = A.ctx[freq] = { ctx, ready: ctx.audioWorklet.addModule(url) };
            const wake = () => { if (ctx.state === 'suspended') ctx.resume(); };
            for (const t of ['pointerdown', 'keydown', 'touchend']) addEventListener(t, wake, { capture: true });
        }
        e.ctx.resume();
        e.ready.then(() => {
            if (Atomics.load(HEAP32, (ctl >> 2) + 3) !== gen) return;
            const outs = Math.min(channels, Math.max(2, e.ctx.destination.maxChannelCount));
            const node = new AudioWorkletNode(e.ctx, 'mlt-ring', { numberOfInputs: 0, numberOfOutputs: 1, outputChannelCount: [outs],
                processorOptions: { buffer: HEAP32.buffer, ctl, ring, frames, channels, gen } });
            node.connect(e.ctx.destination);
        }, err => console.warn('Audio output unavailable:', err));
    }), ctl, ring, frames, channels, freq, generation);
}

static void *feeder(void *arg)
{
    device *d = arg;
    const int ch = d->spec.channels, block = d->spec.samples;
    float *tmp = malloc(d->spec.size);
    if (!tmp) return NULL;
    int32_t beat = atomic_load(&d->heartbeat);
    double beat_time = emscripten_get_now(), clock = beat_time;
    while (atomic_load(&d->running)) {
        double now = emscripten_get_now();
        int32_t b = atomic_load(&d->heartbeat);
        if (b != beat) { beat = b; beat_time = clock = now; }
        else if (now - beat_time > 250) {
            /* No audio device, or audio not yet permitted by the browser: consume the data here so that playback continues. */
            int due = (int) ((now - clock) * d->spec.freq / 1000.0);
            int have = atomic_load(&d->write) - atomic_load(&d->read);
            int n = due < have ? due : have;
            if (due > 0) { clock = now; if (n > 0) atomic_fetch_add(&d->read, n); }
        } else clock = now;
        int queued = atomic_load(&d->write) - atomic_load(&d->read);
        if (atomic_load(&d->paused) || queued + block > RING_FRAMES || queued >= 2 * block) { usleep(2000); continue; }
        memset(tmp, 0, d->spec.size);
        d->spec.callback(d->spec.userdata, (Uint8 *) tmp, (int) d->spec.size);
        int w = atomic_load(&d->write) & (RING_FRAMES - 1), first = RING_FRAMES - w < block ? RING_FRAMES - w : block;
        memcpy(d->ring + w * ch, tmp, first * ch * sizeof(float));
        memcpy(d->ring, tmp + first * ch, (block - first) * ch * sizeof(float));
        atomic_fetch_add(&d->write, block);
    }
    free(tmp);
    return NULL;
}

int SDL_Init(Uint32 f) { (void) f; return 0; }
int SDL_InitSubSystem(Uint32 f) { (void) f; return 0; }
void SDL_QuitSubSystem(Uint32 f) { (void) f; }
void SDL_Quit(void) {}
int SDL_AudioInit(const char *d) { (void) d; return 0; }
const char *SDL_GetError(void) { return "audio output unavailable"; }
int SDL_GetNumAudioDrivers(void) { return 1; }
const char *SDL_GetAudioDriver(int i) { return i ? NULL : "webaudio"; }
const char *SDL_GetCurrentAudioDriver(void) { return "webaudio"; }
int SDL_GetNumAudioDevices(int capture) { return capture ? 0 : 1; }
const char *SDL_GetAudioDeviceName(int i, int capture) { return i || capture ? NULL : "Browser audio output"; }

SDL_AudioDeviceID SDL_OpenAudioDevice(const char *name, int capture, const SDL_AudioSpec *want, SDL_AudioSpec *have, int allowed)
{
    (void) name; (void) allowed;
    if (capture || want->format != AUDIO_F32SYS || want->channels < 1 || want->channels > MAX_CHANNELS) return 0;
    device *d = NULL;
    pthread_mutex_lock(&lock);
    for (int i = 0; i < SLOTS && !d; i++) if (!atomic_load(&devices[i].used)) { d = &devices[i]; atomic_store(&d->used, 1); }
    pthread_mutex_unlock(&lock);
    if (!d) return 0;
    if (!d->ring && !(d->ring = calloc(RING_FRAMES * MAX_CHANNELS, sizeof(float)))) { atomic_store(&d->used, 0); return 0; }
    d->spec = *want;
    if (d->spec.samples < 256) d->spec.samples = 256;
    if (d->spec.samples > RING_FRAMES / 4) d->spec.samples = RING_FRAMES / 4;
    d->spec.size = d->spec.samples * d->spec.channels * sizeof(float);
    if (have) *have = d->spec;
    atomic_store(&d->read, 0); atomic_store(&d->write, 0); atomic_store(&d->paused, 1); atomic_store(&d->running, 1);
    int gen = atomic_fetch_add(&d->generation, 1) + 1;
    js_open((int) d, (int) d->ring, RING_FRAMES, d->spec.channels, d->spec.freq, gen);
    if (pthread_create(&d->feeder, NULL, feeder, d)) { atomic_store(&d->running, 0); atomic_fetch_add(&d->generation, 1); atomic_store(&d->used, 0); return 0; }
    return (SDL_AudioDeviceID) (d - devices) + 1;
}
void SDL_PauseAudioDevice(SDL_AudioDeviceID id, int pause) { if (id && id <= SLOTS) atomic_store(&devices[id - 1].paused, pause); }
void SDL_CloseAudioDevice(SDL_AudioDeviceID id)
{
    if (!id || id > SLOTS) return;
    device *d = &devices[id - 1];
    if (!atomic_load(&d->used) || !atomic_exchange(&d->running, 0)) return; /* already closed, or being closed by another thread */
    pthread_join(d->feeder, NULL);
    atomic_fetch_add(&d->generation, 1); /* tells the worklet to stop */
    atomic_store(&d->used, 0);
}
