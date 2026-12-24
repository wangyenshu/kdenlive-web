/* The small part of the SDL2 audio API that MLT's sdl2_audio consumer uses,
 * implemented on top of an AudioWorklet (see wasm_audio.c). */
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef uint8_t Uint8; typedef uint16_t Uint16; typedef uint32_t Uint32;
typedef uint32_t SDL_AudioDeviceID; typedef uint16_t SDL_AudioFormat;
typedef void (*SDL_AudioCallback)(void *userdata, Uint8 *stream, int len);
typedef struct { Uint8 major, minor, patch; } SDL_version;
typedef struct {
    int freq; SDL_AudioFormat format; Uint8 channels; Uint8 silence; Uint16 samples; Uint16 padding;
    Uint32 size; SDL_AudioCallback callback; void *userdata;
} SDL_AudioSpec;
#define AUDIO_F32SYS 0x8120
#define AUDIO_S16SYS 0x8010
#define SDL_INIT_AUDIO 0x10u
#define SDL_INIT_NOPARACHUTE 0x100000u
#define SDL_AUDIO_ALLOW_CHANNELS_CHANGE 4
#define SDL_AUDIO_ALLOW_ANY_CHANGE 15
#define SDL_MAJOR_VERSION 2
#define SDL_VERSION(v) do { (v)->major = 2; (v)->minor = 30; (v)->patch = 0; } while (0)
int SDL_Init(Uint32 flags); int SDL_InitSubSystem(Uint32 flags); void SDL_QuitSubSystem(Uint32 flags); void SDL_Quit(void);
int SDL_AudioInit(const char *driver); const char *SDL_GetError(void);
int SDL_GetNumAudioDrivers(void); const char *SDL_GetAudioDriver(int i); const char *SDL_GetCurrentAudioDriver(void);
int SDL_GetNumAudioDevices(int capture); const char *SDL_GetAudioDeviceName(int i, int capture);
SDL_AudioDeviceID SDL_OpenAudioDevice(const char *name, int capture, const SDL_AudioSpec *want, SDL_AudioSpec *have, int allowed);
void SDL_PauseAudioDevice(SDL_AudioDeviceID dev, int pause); void SDL_CloseAudioDevice(SDL_AudioDeviceID dev);
#ifdef __cplusplus
}
#endif
