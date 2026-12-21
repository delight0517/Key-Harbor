; Mouse wheel reversal is independent of keyboard mapping.
MouseReverseEnabled(horizontal := false) {
    global app
    return horizontal ? app["mouseReverseHorizontal"] : app["mouseReverse"]
}

ReverseWheel(direction, count := 1) {
    opposite := Map("Up","Down","Down","Up","Left","Right","Right","Left")
    SendEvent("{Blind}{Wheel" opposite[direction] " " Max(1, count) "}")
}

UpdateMouseButton() {
    global app
    if app.Has("mouseButton")
        app["mouseButton"].Text := "Mouse Reverse · " (app["mouseReverse"] ? "ON" : "OFF")
}

MouseSettings(*) {
    global app
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", "Mouse Reverse")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y18 w420 h40", "맥의 자연스러운 스크롤처럼 마우스 휠 방향을 바꿉니다.")
    vertical := d.AddCheckbox("x20 y65 w420 h28", "세로 스크롤 방향 반전")
    horizontal := d.AddCheckbox("x20 y100 w420 h28", "가로 스크롤 방향 반전")
    vertical.Value := app["mouseReverse"]
    horizontal.Value := app["mouseReverseHorizontal"]
    d.AddText("x20 y140 w420 h40", "설정은 키보드 매핑을 일시 중지해도 앱이 실행 중이면 적용됩니다.")
    d.AddButton("x20 y190 w125 h32 Default", "저장").OnEvent("Click", Save)
    d.AddButton("x160 y190 w125 h32", "취소").OnEvent("Click", (*) => d.Destroy())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w460 h240")
    Save(*) {
        app["mouseReverse"] := !!vertical.Value
        app["mouseReverseHorizontal"] := !!horizontal.Value
        file := HarborData "\Settings.ini"
        IniWrite(vertical.Value, file, "Mouse", "ReverseVertical")
        IniWrite(horizontal.Value, file, "Mouse", "ReverseHorizontal")
        UpdateMouseButton()
        d.Destroy()
        SetNotice("Mouse Reverse 설정을 저장했습니다.")
    }
}

#HotIf MouseReverseEnabled()
$*WheelUp::ReverseWheel("Up", A_EventInfo)
$*WheelDown::ReverseWheel("Down", A_EventInfo)
#HotIf MouseReverseEnabled(true)
$*WheelLeft::ReverseWheel("Left", A_EventInfo)
$*WheelRight::ReverseWheel("Right", A_EventInfo)
#HotIf
