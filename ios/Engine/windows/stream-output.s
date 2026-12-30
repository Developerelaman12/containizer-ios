// MTLD3D11DeviceImpl::CreateGeometryShaderWithStreamOutput, 0x180005530 up to 0x1800055c0 (36 instructions)
// x20 bytecode, x27 declaration, w25 its entries, w26 rasterized stream, [sp,#0xc] number of strides, [sp,#0x10] strides
.set refuse, start + 0x154            // 0x180005684
start:
    cbz  w25, refuse
    ldrh w8, [x20]                    // "DX" of "DXBC"
    mov  w9, #0x5844
    cmp  w8, w9
    b.ne refuse
    cmn  w26, #1                      // no rasterized stream: as before
    b.eq strides
    ldr  w9, [x20, #28]               // else only a vertex shader: look at its "SHDR" or "SHEX"
    add  x10, x20, #32
    mov  w15, #0x4853
chunk:
    cbz  w9, refuse
    ldr  w11, [x10], #4
    sub  w9, w9, #1
    add  x11, x11, x20
    ldrh w12, [x11]
    cmp  w12, w15
    b.ne chunk
    ldrh w12, [x11, #10]              // kind of the program: 1 is a vertex shader
    cmp  w12, #1
    b.ne refuse
strides:
    ldr  w8, [sp, #0xc]
    cbnz w8, go
    mov  x8, x27                      // no strides: the entries lie one after another
    mov  w9, w25
    mov  w10, wzr
entry:
    ldrb w11, [x8, #21]               // ComponentCount
    add  x8, x8, #24
    subs w9, w9, #1
    add  w10, w10, w11, lsl #2
    b.ne entry
    mov  w8, #1
    str  w8, [sp, #0xc]
    add  x8, sp, #0x20                // free since the messages are gone
    str  w10, [x8]
    str  x8, [sp, #0x10]
    nop
go:
