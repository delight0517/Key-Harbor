; Global fallback and focused Korean IME switching.
ToggleFocusedIme() {
    hwnd := WinExist("A")
    if !hwnd
        return false
    ctrl := 0
    try ctrl := ControlGetFocus("ahk_id " hwnd)
    target := ctrl ? ctrl : hwnd
    ime := DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", target, "Ptr")
    if !ime
        return false
    try {
        mode := DllCall("SendMessage", "Ptr", ime, "UInt", 0x283, "Ptr", 1, "Ptr", 0, "Ptr")
        next := mode ^ 1
        DllCall("SendMessage", "Ptr", ime, "UInt", 0x283, "Ptr", 2, "Ptr", next, "Ptr")
        return true
    }
    return false
}

StartGlobalMapping() {
    global app
    if app["mode"] != "off"
        return
    rules := app["selected"] != "" ? app["devices"][app["selected"]]["rules"] : app["template"]
    app["globalRules"] := rules.Clone()
    app["globalKeys"] := []
    app["globalDown"] := Map()
    app["globalRoutes"] := Map()
    app["globalCounts"] := Map()
    app["globalLayer"] := false
    needed := Map()
    for source, dst in rules
        for part in StrSplit(source, "+")
            needed[part] := true
    if app["layerTrigger"] != "" {
        needed[app["layerTrigger"]] := true
        for source, dst in app["layer"]
            needed[source] := true
    }
    try {
        for code in needed {
            key := "$*sc" code
            Hotkey(key, GlobalKey.Bind(code, true), "On")
            app["globalKeys"].Push(key)
            Hotkey(key " Up", GlobalKey.Bind(code, false), "On")
            app["globalKeys"].Push(key " Up")
        }
    } catch as e {
        StopGlobalMapping()
        SetNotice("전역 키 등록 실패 · " e.Message)
        return
    }
    app["mode"] := "global"
    app["stateText"].Text := "●  전역 매핑 활성"
    app["toggle"].Text := "매핑 일시 중지"
    SetNotice("선택한 규칙이 모든 키보드에 적용됩니다. 장치별 적용은 Interception 연결이 필요합니다.")
}

GlobalSend(code, down) {
    global app
    if app.Has("dryEvents") {
        app["dryEvents"].Push([code, down])
        return
    }
    SendEvent("{Blind}{sc" code (down ? " down}" : " up}"))
}

MappingTest() {
    global app
    app["gui"].Hide()
    app["dryEvents"] := []
    app["devices"][app["selected"]]["rules"] := Map("15B","38","38","1D")
    app["layerTrigger"] := "11D"
    app["layer"] := Map("1E","3B")
    failed := false
    try {
        StartGlobalMapping()
        AssertTest(app["mode"] = "global", "global hotkey registration")
        GlobalKey("15B", true), GlobalKey("15B", false)
        GlobalKey("38", true), GlobalKey("38", false)
        GlobalKey("11D", true), GlobalKey("1E", true)
        GlobalKey("11D", false), GlobalKey("1E", false)
        events := app["dryEvents"]
        AssertTest(events.Length = 6, "event count")
        AssertTest(events[1][1] = "38" && events[1][2], "Win to Alt")
        AssertTest(events[3][1] = "1D" && events[3][2], "Alt to Ctrl")
        AssertTest(events[5][1] = "3B" && events[5][2] && !events[6][2], "layer output")
        GlobalPress("11D+30"), GlobalRelease("11D+30")
        AssertTest(events.Length = 10 && events[7][1] = "11D" && events[7][2]
            && events[8][1] = "30" && events[8][2] && !events[9][2]
            && events[10][1] = "11D" && !events[10][2], "global extended chord")
        FileAppend("Global mapping and layer tests passed`n", "*")
    } catch as e {
        FileAppend("Mapping test failed: " e.Message " at " e.Line "`n", "*")
        failed := true
    } finally {
        StopMode()
    }
    ExitApp(failed ? 1 : 0)
}

GlobalPress(dst) {
    global app
    if InStr(dst, "+") {
        for part in StrSplit(dst, "+")
            GlobalPress(part)
        return
    }
    if dst = "HANGUL" {
        SendHangul()
        return
    }
    if dst = "START" || dst = "BLOCK"
        return
    counts := app["globalCounts"]
    if counts.Has(dst)
        counts[dst] += 1
    else {
        counts[dst] := 1
        GlobalSend(dst, true)
    }
}

GlobalRelease(dst, allowStart := true) {
    global app
    if InStr(dst, "+") {
        parts := StrSplit(dst, "+")
        Loop parts.Length
            GlobalRelease(parts[parts.Length - A_Index + 1], allowStart)
        return
    }
    if dst = "HANGUL" || dst = "BLOCK" || dst = "CAPSTOGGLE"
        return
    if dst = "START" {
        if allowStart {
            GlobalSend("15B", true)
            GlobalSend("15B", false)
        }
        return
    }
    counts := app["globalCounts"]
    if !counts.Has(dst)
        return
    counts[dst] -= 1
    if !counts[dst] {
        counts.Delete(dst)
        GlobalSend(dst, false)
    }
}

GlobalKey(code, pressed, *) {
    global app
    if app["mode"] != "global"
        return
    down := app["globalDown"], routes := app["globalRoutes"], rules := app["globalRules"]
    if code = app["layerTrigger"] {
        app["globalLayer"] := pressed
        ShowHeldLayer(pressed)
        return
    }
    if pressed {
        if down.Has(code) {
            if routes.Has(code) {
                dst := routes[code]
                if IsKeyAction(dst) && !IsMod(LastActionKey(dst))
                    GlobalSend(LastActionKey(dst), true)
            }
            return
        }
        combo := Chord(code, down)
        if code = "3A" && rules.Has("3A") && rules["3A"] = "HANGUL" && GetKeyState("Shift", "P") {
            SetCapsLockState(!GetKeyState("CapsLock", "T"))
            down[code] := true
            routes[code] := "CAPSTOGGLE"
            return
        }
        if app["globalLayer"] && app["layer"].Has(code)
            dst := app["layer"][code]
        else if InStr(combo, "+") && rules.Has(combo) {
            for part in StrSplit(combo, "+") {
                if part != code && routes.Has(part) {
                    GlobalRelease(routes[part], false)
                    routes.Delete(part)
                }
            }
            dst := rules[combo]
        } else
            dst := rules.Has(code) ? rules[code] : code
        down[code] := true
        routes[code] := dst
        GlobalPress(dst)
    } else {
        if routes.Has(code) {
            GlobalRelease(routes[code])
            routes.Delete(code)
        }
        if down.Has(code)
            down.Delete(code)
    }
}

; Restore the editing view when the held layer key is released.
ShowHeldLayer(held) {
    global app
    if held {
        if !app.Has("previousView")
            app["previousView"] := app["viewLayer"]
        app["viewLayer"] := true
    } else if app.Has("previousView") {
        app["viewLayer"] := app["previousView"]
        app.Delete("previousView")
    }
    SetTimer(RefreshLayerView, -1)
}

RefreshLayerView() {
    global app
    if !app.Has("layerView")
        return
    app["layerView"].Choose(app["viewLayer"] ? 2 : 1)
    PaintKeyboard()
}

StopGlobalMapping() {
    global app
    if app.Has("globalKeys") {
        for key in app["globalKeys"]
            try Hotkey(key, "Off")
        app["globalKeys"] := []
    }
    if app.Has("globalCounts") {
        for dst, count in app["globalCounts"]
            GlobalSend(dst, false)
        app["globalCounts"].Clear()
    }
}

VisualRules() {
    global app
    return app["viewLayer"] ? app["layer"] : app["rules"]
}

ChangeLayerView(ctrl, *) {
    global app
    app["viewLayer"] := ctrl.Value = 2
    app["visualPulse"] := ""
    PaintKeyboard()
}

LayerSettings(*) {
    global app
    StopMode()
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", "Fn 레이어 설정")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y18 w440 h45", "Fn을 누르는 동안 사용할 레이어입니다. Windows에 신호를 보내는 키를 선택하세요.")
    codes := [""], labels := ["사용 안 함"]
    selected := 1
    for code, label in app["keys"] {
        codes.Push(code), labels.Push(label)
        if code = app["layerTrigger"]
            selected := codes.Length
    }
    choice := d.AddDropDownList("x20 y70 w320 Choose" selected, labels)
    d.AddButton("x350 y69 w110 h28", "키 직접 감지").OnEvent("Click", CaptureTrigger)
    d.AddText("x20 y110 w440 h55", "일부 키보드의 Fn은 펌웨어에서만 처리됩니다. 이 경우 오른쪽 Ctrl 같은 키를 레이어 키로 지정할 수 있습니다.")
    d.AddButton("x20 y175 w130 h32", "저장").OnEvent("Click", Save)
    d.AddButton("x165 y175 w130 h32", "취소").OnEvent("Click", CloseLayer)
    d.OnEvent("Close", CloseLayer)
    d.Show("w480 h225")
    Save(*) {
        if app.Has("layerInput")
            app["layerInput"].Stop()
        app["layerTrigger"] := codes[choice.Value]
        app["dirty"] := true
        d.Destroy()
        SetNotice("레이어 키를 변경했습니다. 프로필을 저장하세요.")
    }
    CaptureTrigger(*) {
        if app.Has("layerInput")
            app["layerInput"].Stop()
        input := InputHook("V T5")
        input.KeyOpt("{All}", "N")
        input.OnKeyDown := Captured
        app["layerInput"] := input
        input.Start()
        SetNotice("5초 안에 레이어 키를 누르세요.")
    }
    Captured(input, vk, sc) {
        if !sc
            return
        code := Hex(sc)
        input.Stop()
        index := 0
        for i, existing in codes
            if existing = code
                index := i
        if !index {
            codes.Push(code)
            choice.Add(["SC " code])
            index := codes.Length
        }
        choice.Choose(index)
        SetNotice("레이어 키 감지 · SC " code)
    }
    CloseLayer(*) {
        if app.Has("layerInput")
            app["layerInput"].Stop()
        d.Destroy()
    }
}
