// ARM64 / ARM64e (PAC) 尾跳转安全钩子：
// 在进入 SwiftUI.Text.init<S: StringProtocol> 与 SwiftUI.Toggle.init<S: StringProtocol> 之前，
// 原地把栈上 Swift.String 替换为中文字符串，随后无损尾跳回原函数（完全保留所有参数与 Swift 返回寄存器 ABI）。

.text
.align 4

.extern _framezh_rewrite_swift_string_in_place
.extern _g_orig_swiftui_text_init
.extern _g_orig_swiftui_toggle_init

// Hook 1: _$s7SwiftUI4TextVyACxcSyRzlufC
// x0 = S *content, x1 = S.Type metadata, x2 = StringProtocol witness table
.globl _framezh_hook_text_init
_framezh_hook_text_init:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp x6, x7, [sp, #64]
    str x8,     [sp, #80]

    // C 调用: framezh_rewrite_swift_string_in_place(x0 /* srcPtr */, x1 /* typeMeta */)
    bl _framezh_rewrite_swift_string_in_place

    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x4, x5, [sp, #48]
    ldp x6, x7, [sp, #64]
    ldr x8,     [sp, #80]
    ldp x29, x30, [sp], #96

    adrp x16, _g_orig_swiftui_text_init@PAGE
    ldr  x16, [x16, _g_orig_swiftui_text_init@PAGEOFF]
#if defined(__arm64e__) || __has_feature(ptrauth_calls)
    braaz x16
#else
    br x16
#endif

// Hook 2: _$s7SwiftUI6ToggleVA2A4TextVRszrlE_4isOnACyAEGqd___AA7BindingVySbGtcSyRd__lufC
// x0 = S *title, x1..x3 = Binding<Bool>, x4 = S.Type metadata, x5 = StringProtocol witness table, x8 = indirect Toggle result
.globl _framezh_hook_toggle_init
_framezh_hook_toggle_init:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp x6, x7, [sp, #64]
    str x8,     [sp, #80]

    // C 调用: framezh_rewrite_swift_string_in_place(x0 /* srcPtr */, x4 /* typeMeta */)
    mov x1, x4
    bl _framezh_rewrite_swift_string_in_place

    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x4, x5, [sp, #48]
    ldp x6, x7, [sp, #64]
    ldr x8,     [sp, #80]
    ldp x29, x30, [sp], #96

    adrp x16, _g_orig_swiftui_toggle_init@PAGE
    ldr  x16, [x16, _g_orig_swiftui_toggle_init@PAGEOFF]
#if defined(__arm64e__) || __has_feature(ptrauth_calls)
    braaz x16
#else
    br x16
#endif
