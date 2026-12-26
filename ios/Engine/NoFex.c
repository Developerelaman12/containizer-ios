// The engine asks where the memory of FEX for iOS is. Only a test of its authors uses that FEX, so it is not in this
// app. Games are translated by the FEX among the Windows files, and WineEngine.swift gives that one its memory.
#include "FEXBridge.h"

int64_t fex_get_jit_write_offset(void) { return 0; }
