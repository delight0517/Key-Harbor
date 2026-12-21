; Mouse wheel reversal is independent of keyboard mapping.
ReadScrollSpeed() {
    global HarborData
    value := IniRead(HarborData "\Settings.ini", "Mouse", "ScrollSpeed", "100")
    return IsNumber(value) ? Min(200, Max(25, Integer(value))) : 100
}

WheelTransformEnabled(horizontal := false) {
    global app
    return app["scrollSpeed"] != 100 || (horizontal ? app["mouseReverseHorizontal"] : app["mouseReverse"])
}

#Include WheelMath.ahk


; The low-level hook preserves high-resolution wheel deltas and marks its own
; injected events so they pass through without being transformed again.
StartWheelHook() {
    global app
    app["wheelRemainders"] := Map("v",0,"h",0)
    app["wheelCallback"] := CallbackCreate(WheelHook, "Fast", 3)
    app["wheelHook"] := DllCall("SetWindowsHookExW", "Int", 14, "Ptr", app["wheelCallback"], "Ptr", DllCall("GetModuleHandleW", "Ptr", 0, "Ptr"), "UInt", 0, "Ptr")
    if !app["wheelHook"] {
        CallbackFree(app["wheelCallback"])
        app.Delete("wheelCallback")
        return false
    }
    return true
}
StopWheelHook() {
    global app
    if app.Has("wheelHook") && app["wheelHook"]
        DllCall("UnhookWindowsHookEx", "Ptr", app["wheelHook"])
    if app.Has("wheelCallback")
        CallbackFree(app["wheelCallback"])
}
WheelHook(code, message, data) {
    global app
    if code = 0 && (message = 0x20A || message = 0x20E) {
        extra := NumGet(data, A_PtrSize = 8 ? 24 : 20, "UPtr")
        if extra != 0x4B484252 {
            horizontal := message = 0x20E
            reverse := horizontal ? app["mouseReverseHorizontal"] : app["mouseReverse"]
            speed := app["scrollSpeed"]
            if reverse || speed != 100 {
                delta := NumGet(data, 10, "Short")
                axis := horizontal ? "h" : "v"
                remainder := app["wheelRemainders"][axis]
                output := ScaleWheelRaw(delta, speed, &remainder)
                app["wheelRemainders"][axis] := remainder
                if output {
                    if reverse
                        output := -output
                    DllCall("mouse_event", "UInt", horizontal ? 0x1000 : 0x800, "UInt", 0, "UInt", 0, "UInt", output, "UPtr", 0x4B484252)
                }
                return 1
            }
        }
    }
    return DllCall("CallNextHookEx", "Ptr", 0, "Int", code, "UPtr", message, "Ptr", data, "Ptr")
}
UpdateMouseButton() {
    global app
    if app.Has("mouseButton")
        app["mouseButton"].Text := "스크롤 · " app["scrollSpeed"] "%"
}
MouseSettings(*) {
    ShowDevicePage("mouse")
}
