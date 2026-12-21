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

TransformWheel(direction, delta := 120) {
    global app
    static remainder := Map()
    horizontal := direction = "Left" || direction = "Right"
    reverse := horizontal ? app["mouseReverseHorizontal"] : app["mouseReverse"]
    opposite := Map("Up","Down","Down","Up","Left","Right","Right","Left")
    ; Keep fractional wheel notches between events, separately for each direction.
    key := direction ":" app["scrollSpeed"] ":" reverse
    pending := remainder.Has(key) ? remainder[key] : 0
    ticks := ScaleWheelDelta(delta, app["scrollSpeed"], &pending)
    remainder[key] := pending
    if ticks
        SendEvent("{Blind}{Wheel" (reverse ? opposite[direction] : direction) " " ticks "}")
}

UpdateMouseButton() {
    global app
    if app.Has("mouseButton")
        app["mouseButton"].Text := "스크롤 · " app["scrollSpeed"] "%"
}

MouseSettings(*) {
    ShowDevicePage("mouse")
}

#HotIf WheelTransformEnabled()
$*WheelUp::TransformWheel("Up", A_EventInfo)
$*WheelDown::TransformWheel("Down", A_EventInfo)
#HotIf WheelTransformEnabled(true)
$*WheelLeft::TransformWheel("Left", A_EventInfo)
$*WheelRight::TransformWheel("Right", A_EventInfo)
#HotIf
