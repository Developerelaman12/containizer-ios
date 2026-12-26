// What Swift sees of the engine.
#import "JITAllocator.h"
#import "WineServerBridge.h"
#import "WineProcessBridge.h"
#import "IOSDisplayShim.h"
#import "Winios/Winios.h"
#import "PhoneKey.h"

// These have no header of their own in the engine. The types must be the same as in its Madeira-Bridging-Header.h.
int madeira_metal_gate_install(void);
void madeira_metal_gate_skip_system(int on);

uint64_t madeira_shown_frame_count(void);
void madeira_game_pause_set(int on);
void madeira_set_vsync_locked(int pace);
void madeira_set_display_max_fps(int screen, int wanted);
int madeira_dxmt_has_40_cap(void);

void madeira_audio_set_paused(int on);
int madeira_audio_background(int keep, int mute, int stop);
void madeira_audio_resume_after_interruption(void);
int madeira_audio_check(void);

// Ours, from inner-window.patch.
void winios_place_inner_layers(void);
