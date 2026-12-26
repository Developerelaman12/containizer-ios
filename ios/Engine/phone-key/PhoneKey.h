#ifndef PHONE_KEY_H
#define PHONE_KEY_H

#include <stddef.h>
#include <stdint.h>

/// Makes the key for running games on the iPhone itself, see src/lib.rs.
typedef struct PhoneKey PhoneKey;

/// Begins to listen at a free port. The iPhone shows the name in its settings. Nil if there is no port.
PhoneKey *_Nullable phone_key_open(const char *_Nonnull name);

// What the iPhone must be told about it. It lives as long as the key is open.
uint16_t phone_key_port(const PhoneKey *_Nonnull key);
const char *_Nonnull phone_key_service(const PhoneKey *_Nonnull key);
const uint8_t *_Nonnull phone_key_record(const PhoneKey *_Nonnull key, uint16_t *_Nonnull length);

/// Blocks its thread: 0 after the key was made, 1 after a trouble, 2 after phone_key_stop. Only once for every key.
/// The functions are called on the same thread, `code` with the digits for the settings.
int phone_key_wait(const PhoneKey *_Nonnull key, void *_Nullable context,
                   void (*_Nonnull code)(const char *_Nonnull digits, void *_Nullable context),
                   void (*_Nonnull made)(const uint8_t *_Nonnull bytes, size_t length, void *_Nullable context),
                   void (*_Nonnull failed)(const char *_Nonnull why, void *_Nullable context));

/// From any thread.
void phone_key_stop(const PhoneKey *_Nonnull key);
/// After waiting is over.
void phone_key_close(PhoneKey *_Nonnull key);

#endif
