// Made by Engine/game-repairs.sh from TestDefaults.swift and ConfigCatalog.generated.swift of Madeira 0.3.31 (GPL-3.0 or later).

extension GameRepairs {
    /// Name and value for the engine, then the games: by program, by number in Steam or by folder. %20 is a space.
    static let list = """
    DXMT_D9_QUERY_LOST_MS 5000 steam:240
    DXMT_D9_VB_RANGE 1 steam:254700 exe:bio4.exe
    DXMT_D9_VB_RANGE_INDEXED 1 steam:254700 exe:bio4.exe
    DXMT_LAYER_FORMAT_SAFE 1 exe:war3.exe exe:wizardgraphicalclient.exe steam:799960
    DXMT_MODE_LIST_ANY_BPP 1 steam:731490
    DXMT_QUERY_TS_WATCHDOG 1 exe:wrc9.exe steam:1267540
    DXMT_UPDATE_SUBRESOURCE_STAGING 1 exe:fifa23.exe steam:1811260
    FEX_DISKCACHE 1 exe:re9.exe steam:3764200
    FEX_DISKCACHEMAXFILESIZE 536870912 exe:re9.exe steam:3764200
    MADEIRA_AARCH64_D3DCOMPILER 1 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_APP_DLL_SHADOW vcruntime140.dll exe:hades.exe exe:game_f_x64_eos.exe
    MADEIRA_AUDIO_RETRY_MS 2 exe:ffxiiiimg.exe steam:292120 exe:bh6.exe steam:221040 exe:spaceengine.exe steam:314650 exe:hoi4.exe steam:394360 exe:speedrunners.exe steam:207140
    MADEIRA_AUTO_FIX_KEEP_FURTHER 1 exe:sonic_x_shadow_generations.exe exe:sonicracingcrossworldssteam.exe steam:2513280 steam:2486820
    MADEIRA_BLOCK_RING 1 steam:3227590 exe:mida.exe exe:arphros.exe
    MADEIRA_BUFFER_RTV_EMPTY 1 exe:bf3.exe exe:need%20for%20speed%20the%20run.exe steam:1238820
    MADEIRA_CHILD_NTDLL_OWN 1 steam:1150690 exe:omori.exe
    MADEIRA_CODESIGN_ROOTS 1 steam:287700 exe:mgsvtpp.exe
    MADEIRA_CONSOLE_TITLE_QUIET 1 steam:413150 exe:stardewmoddingapi.exe
    MADEIRA_CPU_COUNT_RANDOM 1 exe:forzahorizon5.exe steam:1551360
    MADEIRA_CS2_VOLATILE_STRIP 1 exe:cs2.exe steam:730
    MADEIRA_CS_X64 1 steam:239140 exe:dyinglightgame.exe steam:374320 exe:darksoulsiii.exe steam:1245620 exe:eldenring.exe steam:814380 exe:sekiro.exe
    MADEIRA_CTX_REFRESH_64 1 steam:5064170 exe:go%20next.exe exe:seaofstars.exe steam:1244090 exe:annihilated.exe steam:2638080 exe:sonsoftheforest.exe steam:1326470 exe:drift%20racing%20online.exe steam:635260 exe:totally%20reliable%20delivery%20service.exe exe:aeons_echo.exe steam:2832330 steam:1569580 exe:blue%20prince.exe steam:2828020 exe:citystate%20metropolis.exe steam:1011670
    MADEIRA_D3D11_GETDATA_PARK 2 steam:1654660 exe:engarde.exe steam:396900 exe:grip.exe steam:1954200 exe:kena.exe steam:1210320 steam:1623730 exe:palworld.exe steam:1977530 steam:495420 exe:stateofdecay2-win64-shipping.exe steam:4573090 exe:pibcremental.exe steam:1092730 steam:710920 exe:darksidersgenesis.exe steam:1971650 exe:octopath_traveler2.exe steam:2701660 exe:dqiiihd2dremake.exe steam:1313140 steam:627270 exe:injustice2.exe
    MADEIRA_D3D11_NO_VIDEO_DEVICE 1 exe:oriwotw.exe steam:1057090 steam:1313140 exe:ftk.exe
    MADEIRA_D3D12_BGRA4 1 steam:2058180
    MADEIRA_D3D12_BUNDLES 1 exe:kingdom%20hearts%20hd%201.5+2.5%20remix.exe steam:2552430
    MADEIRA_D3D12_DXBC_SLOTS 1 exe:sonicracingcrossworlds.exe exe:sonicracingcrossworldssteam.exe exe:sonicracingcrossworldsdemo.exe steam:2486820 steam:3601140 exe:smt5v.exe exe:smt5v-win64-shipping.exe steam:1875830 exe:hi-fi-rush.exe steam:1817230 exe:dead%20space.exe steam:1693980 exe:re7.exe steam:418370 exe:pendriverpro.exe exe:pendriverpro-win64-shipping.exe steam:1458140 exe:kena.exe exe:kena-win64-shipping.exe steam:1954200 exe:spider-man.exe steam:1817070 exe:eldenring.exe steam:1245620 steam:1943950
    MADEIRA_D3D12_INDIRECT_EXPAND 1 steam:1167630 exe:teardown.exe
    MADEIRA_D3D12_NEW_OPTIONS 1 exe:re9.exe steam:3764200
    MADEIRA_D3D12_PLAIN_CUBE 1 exe:sonicracingcrossworlds.exe exe:sonicracingcrossworldssteam.exe exe:sonicracingcrossworldsdemo.exe steam:2486820 steam:3601140 exe:smt5v.exe exe:smt5v-win64-shipping.exe steam:1875830 exe:hi-fi-rush.exe steam:1817230 exe:dead%20space.exe steam:1693980 exe:re7.exe steam:418370 exe:pendriverpro.exe exe:pendriverpro-win64-shipping.exe steam:1458140 exe:kena.exe exe:kena-win64-shipping.exe steam:1954200 exe:spider-man.exe steam:1817070 exe:eldenring.exe steam:1245620 steam:1943950
    MADEIRA_D3D12_RGB10A2_UINT 1 exe:pragmata.exe steam:3357650 exe:re9.exe steam:3764200 exe:re9demo.exe steam:4459100
    MADEIRA_D3D12_ROOT_BUF_LEN 1 exe:sonicracingcrossworlds.exe exe:sonicracingcrossworldssteam.exe exe:sonicracingcrossworldsdemo.exe steam:2486820 steam:3601140 exe:smt5v.exe exe:smt5v-win64-shipping.exe steam:1875830 exe:hi-fi-rush.exe steam:1817230 exe:dead%20space.exe steam:1693980 exe:re7.exe steam:418370 exe:pendriverpro.exe exe:pendriverpro-win64-shipping.exe steam:1458140 exe:kena.exe exe:kena-win64-shipping.exe steam:1954200 exe:spider-man.exe steam:1817070 exe:eldenring.exe steam:1245620 steam:1943950
    MADEIRA_D3D9_DESKTOP_MODE 1 exe:battlefrontii.exe steam:6060
    MADEIRA_D3D9_VARYINGS 1 steam:41000
    MADEIRA_D3DX9_EFFECT_COMPILER 1 exe:ninja.exe steam:35000
    MADEIRA_DBGCORE stub steam:2907670 steam:548430 exe:fsd-win64-shipping.exe
    MADEIRA_DESKTOP_ZORDER 1 exe:robloxstudiobeta.exe exe:robloxstudioinstaller.exe
    MADEIRA_DISPATCHER_QUEUE 1 exe:microsoft%20bubble.exe
    MADEIRA_DISPLAY_FOLLOW_BORDERLESS 1 exe:dyinglightgame.exe steam:239140
    MADEIRA_DNS_REFUSE_CRASH 1 steam:4000 exe:gmod.exe exe:gmod_win64.exe
    MADEIRA_DRAG_PREMOVE_MS 50 exe:balatro.exe steam:2379780
    MADEIRA_DSOUND_FREE_QUARANTINE 1 exe:falloutnv.exe steam:22380 exe:oblivion.exe steam:22330 dir:epic%20games/falloutnewvegas
    MADEIRA_DSOUND_LISTENER_LOCK 1 exe:falloutnv.exe steam:22380 exe:oblivion.exe steam:22330 dir:epic%20games/falloutnewvegas
    MADEIRA_DSOUND_ZERO_ALIGN_GUARD 1 exe:falloutnv.exe steam:22380 exe:oblivion.exe steam:22330 dir:epic%20games/falloutnewvegas
    MADEIRA_DXIL_DUAL_SOURCE 1 steam:1374490 steam:1962700 dir:xboxgames/subnautica%202%20(game%20preview)
    MADEIRA_DXMT_ASYNC_PSO 1 steam:730 exe:cs2.exe steam:1422450 exe:deadlock.exe steam:1048290
    MADEIRA_DXMT_BC_ASTC 1 exe:slimerancher.exe steam:433340 exe:thelongdrive.exe steam:1017180 exe:ultimatechickenhorse.exe steam:386940 exe:dredge.exe exe:f1_2013.exe exe:t6zm.exe exe:gh.exe exe:fsd-win64-shipping.exe steam:548430 steam:1562430 steam:223670 exe:planet%20crafter.exe steam:1284190 exe:theforest.exe steam:242760 exe:schedule%20i.exe steam:3164500 exe:hollow%20knight%20silksong.exe steam:1030300 exe:drift%20legends%202.exe steam:3664010 exe:the%20park%20keeper.exe steam:5484380
    MADEIRA_DXMT_DYN_KEEP_MB 256 exe:fifa.exe exe:fut12go.exe
    MADEIRA_DXMT_DYN_RESERVE 1 steam:227300 exe:eurotrucks2.exe steam:883710 exe:re2.exe steam:952060 exe:re3.exe steam:489830 exe:skyrimse.exe steam:1092730 steam:361420 exe:astro-win64-shipping.exe
    MADEIRA_DXMT_RG32_APPLE9 1 exe:pukey_goddess_shot_trick-win64-shipping.exe steam:4150720
    MADEIRA_DXMT_RING_TRIM 1 exe:thelongdrive.exe steam:1017180 exe:ultimatechickenhorse.exe steam:386940 exe:gh.exe exe:deadlock.exe steam:1422450 steam:1284190 steam:1313140 exe:beamng.drive.x64.exe steam:284160 exe:hoi4.exe exe:left4dead2.exe exe:mudrunner.exe exe:nierautomata.exe exe:oriwotw.exe steam:1057090 exe:peak.exe exe:hollow_knight.exe exe:slimerancher.exe steam:433340 exe:slimerancher2.exe exe:waterparksimulator.exe exe:breachline.exe exe:fsd-win64-shipping.exe steam:548430 exe:denshattack_proto-win64-shipping.exe steam:2524850 exe:thewolfamongusremastered.exe steam:227300 steam:394360 steam:550 steam:675010 steam:524220 steam:3527290 steam:367520 steam:1657630 steam:5393860 steam:3884860
    MADEIRA_DXMT_SMALL_BUFFERS 1 steam:225540 exe:justcause3.exe steam:1332010 exe:stray-win64-shipping.exe steam:394360 exe:hoi4.exe steam:1665140 exe:scarletnexus-win64-shipping.exe steam:1623730 exe:palworld-win64-shipping.exe exe:palworld.exe exe:sifu-win64-shipping.exe exe:sifu.exe steam:1799840 exe:queensdomain-win64-shipping.exe steam:389730 exe:tekkengame-win64-shipping.exe exe:tekken%207.exe steam:2552450 exe:kingdom%20hearts%20iii.exe steam:1180660 exe:tme-win64-shipping.exe
    MADEIRA_EC_KEEP_JIT_REGS 1 exe:forzahorizon6.exe steam:2483190
    MADEIRA_EC_NATIVE_NOWRITE 1 exe:hades2.exe steam:1145350 dir:xboxgames/hades%20ii
    MADEIRA_EC_SMC_BLOCK 1 exe:forzahorizon6.exe steam:2483190
    MADEIRA_EC_VMETA_LOAD_FENCE 1 exe:cs2.exe steam:730
    MADEIRA_EC_VMETA_QUIET_BLOCKS 1 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_EMU_DISPATCH_GAP 1 steam:648800 exe:raft.exe steam:294100 steam:1313140 steam:1030300 steam:333640 exe:coq.exe steam:2416450 steam:1621690 exe:corekeeper.exe dir:xboxgames/hollow%20knight_%20silksong
    MADEIRA_ENUMFONTS_FACENAME 1 steam:39140 exe:ffvii_launcher.exe
    MADEIRA_EXE_WINDOW_CARVE 1 exe:legobatmanlotdk-win64-shipping.exe steam:2215200
    MADEIRA_EXE_WINDOW_NEAR_ALLOC 1 exe:aoe3de_s.exe steam:933110 exe:dungeons-wingdk-shipping.exe dir:xboxgames/minecraft%20dungeons%20ii exe:forzahorizon5.exe steam:1551360
    MADEIRA_EXE_WINDOW_SHORT 1 steam:407810 exe:hr.x64.exe
    MADEIRA_EXE_WINDOW_SMALL_MAIN titanfall2.exe exe:titanfall2.exe steam:1237970
    MADEIRA_FEX_CALLRET_RESERVE_KB 64 steam:3240220 steam:271590 steam:220240
    MADEIRA_FEX_EC_TEARDOWN_CTX 1 steam:1903340 exe:sandfall-win64-shipping.exe
    MADEIRA_FEX_EXIT_RUNAWAY 1 steam:1203620 exe:enshrouded.exe
    MADEIRA_FEX_FLUSH_DIRECTION 1 steam:212680 exe:ftlgame.exe exe:re9.exe steam:3764200
    MADEIRA_FEX_FLUSH_SELFSHARED 1 steam:4530370
    MADEIRA_FEX_INVAL_NULL_THREAD 1 steam:238320 exe:olgame.exe steam:12110 exe:gta-vc.exe
    MADEIRA_FEX_IOSB_WOW 1 exe:plutonium.exe exe:plutonium-launcher-win32.exe exe:plutonium-bootstrapper-win32.exe
    MADEIRA_FEX_KUSER_INLINE 1 exe:shinobi_aov.exe steam:2361770
    MADEIRA_FEX_LINK_RECHECK 1 steam:108600
    MADEIRA_FEX_MOFFS_RIP 1 steam:13250 exe:unreal.exe steam:13240
    MADEIRA_FEX_SMC_CROSSPAGE 1 steam:108600 steam:641990 steam:1313140
    MADEIRA_FEX_STORE_BEFORE_FLAGS 1 exe:re9.exe steam:3764200 steam:212680 exe:ftlgame.exe
    MADEIRA_FEX_TRACKER_OWN_HEAP 1 steam:2694490 steam:1210320 exe:potion%20craft.exe
    MADEIRA_FEX_WOW_TCM_RECURSIVE 1 exe:plutonium.exe exe:plutonium-launcher-win32.exe exe:plutonium-bootstrapper-win32.exe
    MADEIRA_FUTEX_FASTPATH 1 steam:2868840 exe:slaythespire2.exe
    MADEIRA_FWTABLE_TOUCH 1 steam:4530370
    MADEIRA_GETCTX_X18 1 steam:5064170 exe:go%20next.exe exe:seaofstars.exe steam:1244090 exe:annihilated.exe steam:2638080 exe:sonsoftheforest.exe steam:1326470 exe:drift%20racing%20online.exe steam:635260 exe:totally%20reliable%20delivery%20service.exe exe:aeons_echo.exe steam:2832330 steam:1569580 exe:blue%20prince.exe steam:2828020 exe:citystate%20metropolis.exe steam:1011670
    MADEIRA_GL_EMPTY_EXTENSIONS 1 exe:farcry4.exe steam:298110
    MADEIRA_GS_EMPTY_STAGEIN 1 exe:eldenring.exe steam:1245620
    MADEIRA_GUARD_4K 1 steam:2537590 exe:flightsimulator2024.exe
    MADEIRA_GUEST_LOG_LIMIT 2000 exe:robloxstudioinstaller.exe exe:robloxstudiobeta.exe
    MADEIRA_HEAP_TAIL_KEEP 1 exe:rocketleague.exe steam:252950 dir:rocketleague/binaries
    MADEIRA_HIDE_HOST_VERSION_PLIST 1 steam:698780 exe:ddlc.exe
    MADEIRA_HINT_STORM_N 4096 exe:spel2.exe steam:418530
    MADEIRA_HLSL_KEYWORD_NAMES 1 steam:4500 steam:20510 steam:41700 exe:xrengine.exe
    MADEIRA_HLSL_POINT_NAME 1 steam:4500 steam:20510 steam:41700 exe:xrengine.exe
    MADEIRA_HLSL_REGISTER_TARGET 1 steam:4500 steam:20510 steam:41700 exe:xrengine.exe
    MADEIRA_HLSL_SM1_TEXLD 1 steam:4500 steam:20510 steam:41700 exe:xrengine.exe
    MADEIRA_ICMP_CTX_FIX 1 exe:robloxstudiobeta.exe exe:robloxplayerbeta.exe exe:robloxstudioinstaller.exe
    MADEIRA_IMPORT_APPDIR 1 steam:698780 exe:ddlc.exe
    MADEIRA_INPUT_MSG_TRACE 1 exe:peeping%20dorm%20manager.exe
    MADEIRA_KILL_REAP 1 steam:220240 steam:298110
    MADEIRA_KK_DEVICE_BARRIERS 1 steam:1174180 exe:rdr2.exe
    MADEIRA_KK_METAL_ARCHIVE 1 exe:detroitbecomehuman.exe steam:1222140
    MADEIRA_KK_TESS_INDIRECT 1 steam:1203620 exe:enshrouded.exe
    MADEIRA_LATE_WINRT_CLASSES 1 exe:minecraft.windows.exe
    MADEIRA_LAZY_PH_NOTIFY 1 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_NFSW_BATCH 1 exe:nfsw.exe
    MADEIRA_NV12 1 steam:4150720 exe:pukey_goddess_shot_trick-win64-shipping.exe
    MADEIRA_OPENSSL_OLD_SHA 1 steam:521890 steam:851890
    MADEIRA_OPTIN_DLLS mfplay exe:oar-win64-shipping.exe steam:2551020 exe:nightfallclient-win64-shipping.exe steam:1430190 exe:rsdragonwilds-win64-shipping.exe steam:1374490 exe:stateofdecay2-win64-shipping.exe steam:495420 exe:polaris-win64-shipping.exe steam:1778820 exe:denshattack_proto-win64-shipping.exe steam:2524850 exe:raccoonch1-win64-shipping.exe steam:2504480 steam:2402790 exe:pendriverpro-win64-shipping.exe steam:1458140 exe:sandfall-win64-shipping.exe steam:1903340 exe:fsd-win64-shipping.exe steam:548430 exe:ac2-win64-shipping.exe steam:805550 exe:ffrs-win64-shipping.exe steam:3259780 exe:grip-win64-shipping.exe steam:396900 steam:1912410 dir:xboxgames/minecraft%20dungeons%20ii exe:saofb-win64-shipping.exe steam:626690 steam:2453060 exe:motorslice-win64-shipping.exe exe:oac-win64-shipping.exe steam:1977530 steam:1721470 exe:asphalt9_steam_x64_rtl.exe steam:1815780
    MADEIRA_ORPHAN_SAFE_READ 1 steam:813780 exe:aoe2de_s.exe
    MADEIRA_OVERLAPPED_SYSTEM_APC 1 steam:220240 exe:fc3updatersteam.exe steam:2225070 exe:trackmania.exe exe:farcry3.exe exe:farcry3_d3d11.exe steam:2290180 exe:ridersrepublic.exe steam:460920 exe:steep.exe dir:epic%20games/trackmanianext
    MADEIRA_PASS_MERGE_ARGBUF 1 steam:3607440
    MADEIRA_PASS_MERGE_COMPUTE 1 steam:3607440
    MADEIRA_PLACE_PROOF_KEEP 1 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_POOL_FIT 1 exe:rocketleague.exe steam:252950 exe:spaceengine.exe steam:314650 exe:hoi4.exe steam:394360 dir:rocketleague/binaries
    MADEIRA_POOL_RESERVE_LEND 1 exe:blender.exe steam:2059530 steam:1490890 exe:apk-win64-shipping.exe exe:poppy_playtime-win64-shipping.exe steam:1721470 steam:365670
    MADEIRA_POOL_STRAY_KEEP 1 exe:cyberpunk2077.exe steam:1091500
    MADEIRA_POOL_TOPUP 1 steam:3357650 steam:1490890 steam:2059530 steam:1637320 exe:domekeeper.exe exe:fe.exe
    MADEIRA_PUKEY_BINNED3_AUTO 1 steam:4150720 exe:pukey_goddess_shot_trick-win64-shipping.exe
    MADEIRA_QPC_SPIN_GAPS 1 steam:495420 steam:374320 steam:1718570 steam:2868840 steam:3607440 steam:2131650
    MADEIRA_QPC_SPIN_RELIEF 100 exe:stateofdecay2-win64-shipping.exe steam:495420 exe:darksoulsiii.exe steam:374320 exe:astlibra.exe steam:1718570 exe:slaythespire2.exe steam:2868840 steam:3607440 steam:2131650 exe:sekiro.exe steam:814380
    MADEIRA_REPORT_HZ 1 steam:1030300 dir:xboxgames/hollow%20knight_%20silksong
    MADEIRA_REPORT_TRACE 1 steam:307690 steam:1912410 steam:1551360 steam:4066520 steam:108600 steam:233860 steam:7670 steam:3192310 steam:34190 steam:21090 steam:322170 steam:3601140 steam:5471710 steam:2215260 steam:3905010 steam:21690 steam:264710 steam:5064170 steam:620 steam:1245620 steam:230290 steam:2486820 steam:1048290 steam:287700 exe:sdhdship.exe exe:projectzomboid64.exe exe:samorost3.exe exe:kenshi_x64.exe exe:bioshock.exe exe:minecraft.windows.exe exe:microsoft%20bubble.exe exe:x-plane%2011%20installer.exe exe:farmingsimulator2019game.exe exe:geometrydash.exe exe:opgg.exe exe:re9demo.exe exe:mylittlepony_x64.exe exe:go%20next.exe exe:mgsvtpp.exe exe:subnautica.exe exe:dirttown.exe exe:scott.exe
    MADEIRA_RESERVED_MERGE_GUARD 1 steam:2225070 exe:trackmania.exe steam:298110 exe:farcry4.exe steam:243470 exe:watch_dogs.exe steam:2281730 exe:combatmaster.exe steam:2290180 exe:ridersrepublic.exe steam:460920 exe:steep.exe dir:epic%20games/trackmanianext steam:220240 exe:fc3updatersteam.exe exe:uplaylaunch.exe exe:ubisoftconnect.exe exe:upc.exe steam:33230 exe:assassinscreediigame.exe
    MADEIRA_ROTTR_BACKBUFFER 1 exe:rottr.exe steam:391220
    MADEIRA_RPC_ASSOC_REBIND 1 steam:50130 exe:mafia2.exe
    MADEIRA_SC2_ARENA_TOP_MB 8192 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_SC2_ARENA_TOP_SWAP 1 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_SC2_META_LEND 1 exe:beamng.drive.x64.exe steam:284160
    MADEIRA_SCM_WOW64_NATIVE 1 exe:fifa.exe exe:fut12go.exe steam:223670 exe:f1_2013.exe steam:17410 exe:mirrorsedge.exe
    MADEIRA_SELF_VM_WRITE 1 steam:1551360 exe:forzahorizon5.exe
    MADEIRA_SELF_WRITE 1 steam:2225070 exe:trackmania.exe steam:298110 exe:farcry4.exe steam:243470 exe:watch_dogs.exe steam:2281730 exe:combatmaster.exe steam:2290180 exe:ridersrepublic.exe steam:460920 exe:steep.exe dir:epic%20games/trackmanianext steam:220240 exe:fc3updatersteam.exe exe:uplaylaunch.exe exe:ubisoftconnect.exe exe:upc.exe steam:33230 exe:assassinscreediigame.exe
    MADEIRA_SELF_WRITE_PRIVATE 1 steam:2225070 exe:trackmania.exe steam:2281730 exe:combatmaster.exe steam:2290180 exe:ridersrepublic.exe steam:460920 exe:steep.exe dir:epic%20games/trackmanianext
    MADEIRA_SHORT_MAP_HOLD_WALK 1 steam:250900 exe:isaac-ng.exe steam:224760 exe:fez.exe steam:219150 exe:hotlinemiami.exe steam:274170
    MADEIRA_SHORT_MAP_WOW_SLOT 1 steam:250900 exe:isaac-ng.exe steam:224760 exe:fez.exe steam:219150 exe:hotlinemiami.exe steam:274170
    MADEIRA_SLEEP_KERNEL_APC 1 steam:220240 exe:fc3updatersteam.exe steam:298110 exe:farcry4.exe steam:2225070 exe:trackmania.exe steam:2290180 exe:ridersrepublic.exe steam:460920 exe:steep.exe dir:epic%20games/trackmanianext
    MADEIRA_SMC_HOT_PAGE 0 steam:339800 exe:huniepop.exe steam:426790 exe:growup.exe steam:1840490 exe:christmas%20massacre.exe
    MADEIRA_STACK_LOW_ALIAS 1 exe:gg2game.exe steam:511740
    MADEIRA_SUSPEND_LOCK_SAFE 1 steam:4380490 exe:catmailco.exe steam:4530370 exe:fm.exe steam:2508780 exe:sosgrandbazaar.exe exe:peepinghg2.exe exe:yakuzarogue.exe steam:2333000 exe:carpenter.exe steam:2638080 exe:annihilated.exe steam:3636770 exe:servantofthelake.exe
    MADEIRA_SWAP_RETRY_BGRA8 1 steam:578330 exe:legolcur_dx11.exe
    MADEIRA_SYNC_LEAN 1 steam:2868840 exe:slaythespire2.exe
    MADEIRA_SYSCALL_OUT_GUARD 1 exe:stagetour.exe steam:4452700 exe:sky.exe steam:2325290 exe:dungeons-win64-shipping.exe steam:1672970
    MADEIRA_SYSTEM_DPI_96 1 exe:portal2.exe steam:620
    MADEIRA_SYSTEM_MSVCRT 1 exe:splintercell3.exe steam:13570
    MADEIRA_TERMINATE_BUSY 1 exe:p5r.exe steam:1687950
    MADEIRA_THREAD_FAULT_ISOLATE GfeSDK.dll exe:tekken%207.exe exe:tekkengame-win64-shipping.exe steam:389730
    MADEIRA_TINY_WINDOW_FIX 1 steam:227300 steam:270880 exe:eurotrucks2.exe exe:amtrucks.exe
    MADEIRA_TLS_X64 1 steam:239140 exe:dyinglightgame.exe steam:374320 exe:darksoulsiii.exe steam:1245620 exe:eldenring.exe steam:814380 exe:sekiro.exe
    MADEIRA_TRACKPAD_AUTO_LOOK 1 exe:portal2.exe steam:620
    MADEIRA_UCRT_ATTACH_ORDER 1 exe:robloxstudiobeta.exe exe:robloxstudioinstaller.exe
    MADEIRA_UCRT_GIVE_ALLOC 1 exe:robloxstudiobeta.exe exe:robloxstudioinstaller.exe
    MADEIRA_VA_HINT_PAST_END 1 steam:418530 exe:spel2.exe
    MADEIRA_VMODE_DEPTHS 1 exe:gta3.exe exe:gta-vc.exe steam:12100 steam:12110
    MADEIRA_VMODE_SESSION_SIZE 1 exe:re0hd.exe steam:339340 exe:battlefrontii.exe steam:6060
    MADEIRA_VULKAN_OFF_ICD 1 steam:2835570 steam:3431550 exe:wild_cosmos_demo_windows.exe steam:5037200 exe:volleyball.exe exe:harem-colony.exe exe:purrcorrectional.exe
    MADEIRA_WAIT_CHILDREN 1 exe:robloxstudioinstaller.exe exe:eosbootstrapper.exe
    MADEIRA_WEBVIEW2_NO_SANDBOX 1 exe:battle.net.exe exe:overwatch.exe exe:overwatch_loader.exe steam:2357570
    MADEIRA_WEB_WINDOW 1 exe:bambu-studio.exe
    MADEIRA_WG_64BIT 1 exe:oar-win64-shipping.exe steam:2551020 exe:nightfallclient-win64-shipping.exe steam:1430190 exe:rsdragonwilds-win64-shipping.exe steam:1374490 exe:stateofdecay2-win64-shipping.exe steam:495420 exe:polaris-win64-shipping.exe steam:1778820 exe:denshattack_proto-win64-shipping.exe steam:2524850 exe:raccoonch1-win64-shipping.exe steam:2504480 steam:2402790 exe:pendriverpro-win64-shipping.exe steam:1458140 exe:sandfall-win64-shipping.exe steam:1903340 exe:fsd-win64-shipping.exe steam:548430 exe:ac2-win64-shipping.exe steam:805550 exe:ffrs-win64-shipping.exe steam:3259780 exe:grip-win64-shipping.exe steam:396900 steam:1912410 dir:xboxgames/minecraft%20dungeons%20ii exe:saofb-win64-shipping.exe steam:626690 steam:2453060 exe:motorslice-win64-shipping.exe exe:oac-win64-shipping.exe steam:1977530 steam:1721470 exe:oriwotw.exe steam:1057090 steam:1313140 exe:ftk.exe
    MADEIRA_WG_AVC_APERTURE 1 steam:4150720 exe:pukey_goddess_shot_trick-win64-shipping.exe
    MADEIRA_WG_AVC_REFUSE 1 exe:yakuza5.exe steam:1105510
    MADEIRA_WG_VIDEO_FORMAT argb32 exe:oriwotw.exe steam:1057090 steam:1313140 exe:ftk.exe
    MADEIRA_WINSXS_AMD64_COMCTL 1 exe:robloxstudiobeta.exe exe:robloxstudioinstaller.exe
    MADEIRA_WINSXS_X64_COMCTL 1 exe:re9.exe steam:3764200 exe:hoi4.exe steam:394360
    MADEIRA_WNDPROC_PE 1 exe:blackops3.exe steam:311210
    MADEIRA_WOW64_TOKEN_NULL_SID 1 steam:4000 exe:gmod.exe
    MADEIRA_WOW_ALLOC_INSIDE 1 exe:isaac-ng.exe steam:250900
    MADEIRA_WOW_KEEP_ALERT 1 steam:359870 exe:ffx.exe exe:ffx-2.exe exe:dredge.exe steam:1562430 steam:1150690
    MADEIRA_WOW_RWX_PLAIN 1 steam:1089980 exe:henrystickmin.exe steam:339800 exe:huniepop.exe steam:426790 exe:growup.exe steam:1840490 exe:christmas%20massacre.exe
    MADEIRA_WOW_RWX_PLAIN_REREAD 1 steam:1089980 exe:henrystickmin.exe steam:339800 exe:huniepop.exe steam:426790 exe:growup.exe steam:1840490 exe:christmas%20massacre.exe
    MADEIRA_WOW_SMALL_VA_SLOTS 3 steam:15100 exe:assassinscreed_game.exe steam:49520 exe:borderlands2.exe steam:35140 exe:shippingpc-bmgame.exe steam:200260 exe:batmanac.exe
    MADEIRA_WR_STRIP_NOEXEC 1 steam:292120 exe:ffxiiiimg.exe steam:294100 exe:rimworld.exe steam:282800 exe:100orange.exe
    MADEIRA_X64_HOOK_MIRROR 1 exe:gk12.exe steam:2401970
    MADEIRA_X64_HOOK_ZONE 1 steam:2225070 exe:trackmania.exe steam:298110 exe:farcry4.exe steam:243470 exe:watch_dogs.exe steam:2281730 exe:combatmaster.exe steam:2290180 exe:ridersrepublic.exe steam:460920 exe:steep.exe dir:epic%20games/trackmanianext
    MADEIRA_X64_IMAGE_AUTO_RUN 1 exe:p5r.exe exe:jwe.exe exe:jwe2.exe exe:needforspeedheat.exe steam:1222680 exe:sonicracingcrossworlds.exe exe:sonicracingcrossworldssteam.exe steam:2486820 exe:undisputed.exe steam:1451190 exe:minecraft.windows.exe steam:1687950 steam:648350 steam:1244460
    MADEIRA_X64_NOCOPY_DATAIMP 1 steam:1721470 steam:292030 steam:1091500 exe:redprelauncher.exe
    MADEIRA_X64_RWX_PLAIN 1 steam:1127400 exe:mindustry.exe exe:starsector.exe dir:fractal%20softworks/starsector
    MADEIRA_XAUDIO2_CALLBACK_ORDER 1 exe:tesv.exe steam:72850
    MADEIRA_XAUDIO2_KEEP_BUILTIN 1 exe:ssss.exe steam:348710 exe:f1_2013.exe steam:329440 steam:202970 steam:202990 steam:212910 steam:223670
    MADEIRA_YIELD_WORK 1 exe:battlefrontii.exe steam:6060
    MADEIRA_ZINK_SAMPLERS_32 1 steam:2868840 exe:slaythespire2.exe
    """
}
