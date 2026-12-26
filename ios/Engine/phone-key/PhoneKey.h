#ifndef PHONE_KEY_H
#define PHONE_KEY_H

#include <stddef.h>
#include <stdint.h>

// What the app does for itself in the place of a computer, see src/lib.rs.

// MARK: The key for running games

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

// MARK: The permission of Apple to open the app, which lasts 7 days

// Why something has not worked.
enum {
    PHONE_TROUBLE_OTHER = 1,
    PHONE_TROUBLE_STOPPED,
    PHONE_TROUBLE_NO_ANSWER,
    /// Apple says no, with its own number.
    PHONE_TROUBLE_REFUSED,
    /// This Apple ID has not signed the app.
    PHONE_TROUBLE_OTHER_APPLE_ID,
    PHONE_TROUBLE_SIGN_IN_AGAIN,
    /// Only a new installation helps.
    PHONE_TROUBLE_INSTALL_AGAIN,
    PHONE_TROUBLE_BAD_KEY,
};

typedef void (*PhoneDone)(const uint8_t *_Nonnull bytes, size_t length, void *_Nullable context);
/// The words are for the log.
typedef void (*PhoneFailed)(int trouble, int64_t code, const char *_Nonnull words, void *_Nullable context);

// They block their thread and call one of the two functions on it before they return.

/// Gives what to keep instead of the password. `team` is the one that has signed the app.
/// `ask` gets a question about the code from Apple and writes the answer, both in JSON, see src/apple.rs.
void apple_sign_in(const char *_Nonnull apple_id, const char *_Nonnull password, const char *_Nonnull team, void *_Nullable context,
                   void (*_Nonnull ask)(const char *_Nonnull question, char *_Nonnull answer, size_t size, void *_Nullable context),
                   PhoneDone _Nonnull done, PhoneFailed _Nonnull failed);

/// Asks Apple for a new permission in the place of the old one. Needs the internet, but not the VPN.
void apple_new_profile(const uint8_t *_Nonnull account, size_t account_length, const uint8_t *_Nonnull old, size_t old_length,
                       const char *_Nonnull name, void *_Nullable context, PhoneDone _Nonnull done, PhoneFailed _Nonnull failed);

/// Hands it over to the iPhone. Needs the VPN and the key, but not the internet.
void phone_install_profile(const uint8_t *_Nonnull key, size_t key_length, const char *_Nonnull address, uint16_t port,
                           const uint8_t *_Nonnull profile, size_t profile_length, void *_Nullable context,
                           PhoneDone _Nonnull done, PhoneFailed _Nonnull failed);

#endif
