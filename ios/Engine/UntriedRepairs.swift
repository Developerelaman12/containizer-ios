import Darwin

/// Repairs of the engine that its authors have not tried on an iPhone yet. They work unless they are switched off, and
/// every public release of the engine switches them off. So does Containizer. The list is `publicOff` in TestDefaults.swift
/// of the engine.
///
/// Left on here although it is on that list: MADEIRA_OPENSSL_OLD_SHA. Unreal games of 2016 to 2019 carry OpenSSL 1.0.2,
/// whose SHA-1 for processors with that instruction returns to a wrong address on Windows. Such a game ended about a
/// minute after its start, as soon as it had an internet connection (The Joy of Creation: Story Mode, three times out of
/// three on 2026-12-27, `rip=0x3c`).
enum UntriedRepairs {
    private static let names = """
        MADEIRA_AARCH64_D3DCOMPILER MADEIRA_GETCTX_NULL MADEIRA_CS2_VOLATILE_STRIP MADEIRA_POINTER_PREMOVE
        MADEIRA_QUEUE_KEEP_UPS MADEIRA_ALLOW_ARM64_ENTRIES MADEIRA_EXTERNAL_STAT_VALIDATE
        MADEIRA_DOCK_GAME_ALIVE_GRACE MADEIRA_DOCK_INSTALL_DIR_SAMEFILE MADEIRA_D3D12_VIEWPORT_ARRAYS
        MADEIRA_D3D12_COPY_BC_BLOCKS MADEIRA_DXMT_SHADER_FIXES MADEIRA_D3D9_VARYINGS MADEIRA_D3D9_BLOCK_CONSTANTS
        MADEIRA_D3D9_CLEAR_SRGB MADEIRA_DXMT_HOOK_ONCE MADEIRA_DXMT_NULL_SAMPLER MADEIRA_DXMT_UAV_ONLY_SIZE
        MADEIRA_DXMT_CLEAR3D_ONCE MADEIRA_KK_REAL_FORMATS MADEIRA_KK_PLAIN_TEMPS MADEIRA_VK_SWAPCHAIN_CHAIN
        MADEIRA_WINDOW_NO_FADE MADEIRA_ZINK_BATCH_SIZE MADEIRA_QPC_TIGHT_SYNC
        MADEIRA_MOUSE_POINTER_OWN MADEIRA_DINPUT_PAD_GUIDS MADEIRA_WOW_HOOK_CHAIN MADEIRA_AUDIO_VOLUME
        MADEIRA_AUDIO_QPC MADEIRA_FOREGROUND_RETURN MADEIRA_KEY_REPEAT_STOP MADEIRA_DINPUT_QUIET_ACQUIRE
        MADEIRA_INPUT_INTERNAL_SKIP MADEIRA_FEX_FIST_RANGE MADEIRA_FEX_SMC_LATE_STATE MADEIRA_FEX_TRAP_SIBLING
        MADEIRA_FEX_SMALL_REPAIRS MADEIRA_FEX_EARLY_TRAP MADEIRA_MEM_SMALL_REPAIRS MADEIRA_XATTR_ONE_LIST
        MADEIRA_FX_FRESH_SHADERS MADEIRA_FEX_TRACKER_OWN_HEAP MADEIRA_WOW_OLDPROT_AFTER
        """

    /// Before the engine reads any of them.
    static func switchOff() {
        for name in names.split(whereSeparator: \.isWhitespace) { setenv(String(name), "0", 1) }
    }
}
