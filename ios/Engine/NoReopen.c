// The helper of the engine can open its app again after a game, with a library that Containizer does not have. Nothing
// here asks for that yet, but the helper is used unchanged and needs these two names.
#include "MadeiraRPPairing.h"

int32_t madeira_rppairing_reopen_app(const uint8_t *pairing, size_t pairing_len, const char *host, uint16_t port, const char *bundle_id,
                                     int32_t pid, MadeiraRPPairingReadyCallback ready, void *context, uint32_t *out_pid, char **error) {
    return 3;
}

void madeira_rppairing_string_free(char *string) {}
