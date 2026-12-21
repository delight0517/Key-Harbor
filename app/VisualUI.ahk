BuildUI() {
    global app
    g := Gui("-MaximizeBox", "Key Harbor 0.3.0 · 키보드 작업실")
    app["gui"] := g
    g.BackColor := "EEF2F8"
    g.MarginX := 0, g.MarginY := 0
    g.OnEvent("Close", (*) => ExitApp())
    g.AddText("x0 y0 w1028 h72 Background172B4D")
    g.SetFont("s19 Bold cFFFFFF", "Segoe UI")
    g.AddText("x28 y15 w205 h38 Background172B4D +0x200", "Key Harbor 0.3.0")
    g.SetFont("s10 cB9CBE5")
    g.AddText("x250 y22 w300 h28 Background172B4D +0x200", "키보드 작업실")
    g.SetFont("s10 Bold cE0E9F5")
    app["stateText"] := g.AddText("x704 y20 w296 h32 Background263E60 +Center +0x200", "●  매핑 일시 중지")
    g.SetFont("s9 Bold c526783")
    g.AddText("x28 y86 w410 h22", "키보드")
    g.AddText("x486 y86 w225 h22", "프로필")
    StudioButton(g, "x744 y82 w256 h24", "사용자 / 프로필 관리", "DCE6F4", "24456D", OpenProfileMenu)
    g.SetFont("s10 c263650")
    app["deviceDD"] := g.AddDropDownList("x28 y111 w440 Choose1")
    app["deviceDD"].OnEvent("Change", DeviceChanged)
    app["profileDD"] := g.AddDropDownList("x486 y111 w240 Choose1")
    app["profileDD"].OnEvent("Change", SwitchProfile)
    StudioButton(g, "x744 y109 w120 h32", "장치", "DCE6F4", "24456D", OpenDeviceMenu)
    StudioButton(g, "x874 y109 w126 h32", "설정", "DCE6F4", "24456D", OpenSettingsMenu)
    app["deviceStatus"] := g.AddText("x28 y145 w972 h20 c526783", "")
    g.SetFont("s13 Bold c203756")
    g.AddText("x28 y170 w130 h26", "키 배치")
    g.SetFont("s9 c263650", "Segoe UI")
    app["layerView"] := g.AddDropDownList("x165 y168 w170 Choose1", ["기본 레이어","Fn 레이어"])
    app["layerView"].OnEvent("Change", ChangeLayerView)
    StudioButton(g, "x348 y167 w130 h26", "Fn 키 설정", "DCE6F4", "24456D", LayerSettings)
    app["mouseButton"] := StudioButton(g, "x488 y167 w150 h26", "Mouse Reverse", "DCE6F4", "24456D", MouseSettings)
    g.SetFont("s9 c526783")
    g.AddText("x650 y173 w350 h22 +Right", "파랑 · 선택     보라 · 매핑됨")
    g.AddText("x20 y203 w988 h302 Background314767")
    app["keyControls"] := Map()
    app["keyColors"] := Map()
    app["visualSelected"] := "3A"
    app["visualPulse"] := ""
    rows := [
        "01:1.25 _:.5 3B 3C 3D 3E _:.5 3F 40 41 42 _:.5 43 44 57 58",
        "29 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E:2",
        "0F:1.5 10 11 12 13 14 15 16 17 18 19 1A 1B 2B:1.5",
        "3A:1.75 1E 1F 20 21 22 23 24 25 26 27 28 1C:2.25",
        "2A:2.25 2C 2D 2E 2F 30 31 32 33 34 35 36:2.75",
        "1D:1.25 15B:1.25 38:1.25 39:7.5 138:1.25 15C:1.25 11D:1.25"
    ]
    for rowIndex, row in rows {
        x := 32.0, y := 213 + (rowIndex - 1) * 47
        for item in StrSplit(row, " ") {
            parts := StrSplit(item, ":")
            code := parts[1], units := parts.Length > 1 ? Float(parts[2]) : 1
            width := Round(units * 64)
            if code != "_" {
                g.SetFont("s10 Norm c263650", "Segoe UI")
                key := g.AddText("x" Round(x) " y" y " w" (width - 5) " h40 +0x100 +Center +0x200 BackgroundFFFFFF", VisualKeyName(code))
                key.OnEvent("Click", VisualSelect.Bind(code))
                app["keyControls"][code] := key
                app["keyColors"][code] := "FFFFFF"
            }
            x += width
        }
    }
    g.AddText("x20 y518 w988 h100 BackgroundFFFFFF")
    g.SetFont("s9 Bold c526783")
    app["visualTitle"] := g.AddText("x36 y529 w200 h20 BackgroundFFFFFF", "선택 · Caps Lock")
    g.AddText("x245 y529 w320 h20 BackgroundFFFFFF", "출력 동작")
    codes := ["HANGUL","START"], labels := ["한/영 전환","Windows 시작 메뉴"]
    for code, label in app["keys"] {
        codes.Push(code), labels.Push(label)
    }
    app["visualActions"] := codes
    g.SetFont("s10 c263650")
    app["visualActionDD"] := g.AddDropDownList("x245 y553 w410 Choose1", labels)
    StudioButton(g, "x674 y552 w140 h34", "키에 적용", "2866B5", "FFFFFF", ApplyVisual)
    StudioButton(g, "x825 y552 w165 h34", "기본 동작 복원", "E6ECF5", "24456D", RestoreVisual)
    ; Keep the rule list for editing and automated checks. The menu opens its own view.
    app["list"] := g.AddListView("x0 y0 w10 h10 Hidden", ["입력","동작"])
    StudioButton(g, "x28 y633 w152 h36", "물리 키 확인", "DCE6F4", "24456D", ToggleCapture)
    StudioButton(g, "x190 y633 w140 h36", "모의 입력", "DCE6F4", "24456D", SimulateVisual)
    StudioButton(g, "x650 y633 w140 h36", "저장", "DCE6F4", "24456D", SaveProfile)
    app["toggle"] := StudioButton(g, "x800 y633 w200 h36", "매핑 시작", "146D62", "FFFFFF", ToggleMapping)
    g.SetFont("s9 c526783", "Segoe UI")
    app["notice"] := g.AddText("x28 y682 w972 h36", "키를 선택해 출력 동작을 지정하세요.")
    g.Show("w1028 h730")
    UpdateProfiles()
    RefreshRules()
    UpdateMouseButton()
}
StudioButton(g, options, label, bg, fg, callback) {
    g.SetFont("s10 Bold c" fg, "Segoe UI")
    ctrl := g.AddText(options " +0x100 +Center +0x200 Background" bg, label)
    ctrl.OnEvent("Click", callback)
    return ctrl
}
OpenDeviceMenu(*) {
    m := Menu()
    m.Add("장치 연결", AddDevice)
    m.Add("선택 장치 연결 해제", RemoveDevice)
    m.Show()
}
OpenProfileMenu(*) {
    m := Menu()
    m.Add("사용자 / 프로필 새로 만들기", NewProfile)
    m.Add("현재 프로필 이름 편집", RenameProfile)
    m.Add("현재 프로필 삭제", DeleteProfile)
    m.Show()
}
OpenSettingsMenu(*) {
    m := Menu()
    m.Add("한/영 · 전역 설정", ImeSettings)
    m.Add("업데이트 설정", UpdateSettings)
    m.Add("업데이트 확인", (*) => CheckUpdates(true))
    m.Add("개인정보 안내", (*) => Run(A_ScriptDir "\Privacy.txt"))
    m.Add("규칙 목록", RuleListWindow)
    m.Add("조합 규칙 추가", AddRule)
    m.Add("Fn 레이어 설정", LayerSettings)
    m.Add("시작 대체 조합 설정", (*) => RuleDialog("1D+38+39", true))
    m.Add()
    m.Add("프로필 새로 만들기", NewProfile)
    m.Add("프로필 이름 편집", RenameProfile)
    m.Add("프로필 삭제", DeleteProfile)
    m.Show()
}
RuleListWindow(*) {
    global app
    if !RequireSelected()
        return
    StopMode()
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", "규칙 목록")
    d.SetFont("s10", "Segoe UI")
    lv := d.AddListView("x16 y16 w460 h220 -Multi Grid", ["입력","출력"])
    keys := []
    for src, dst in app["rules"] {
        keys.Push(src)
        lv.Add(, KeyLabel(src), ActionLabel(dst))
    }
    lv.ModifyCol(1, 230), lv.ModifyCol(2, 210)
    lv.OnEvent("DoubleClick", Edit)
    d.AddButton("x16 y248 w100 h30", "편집").OnEvent("Click", Edit)
    d.AddButton("x126 y248 w100 h30", "삭제").OnEvent("Click", Remove)
    d.AddButton("x376 y248 w100 h30", "닫기").OnEvent("Click", (*) => d.Destroy())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w492 h294")
    Edit(*) {
        row := lv.GetNext()
        if row {
            src := keys[row]
            d.Destroy()
            RuleDialog(src)
        }
    }
    Remove(*) {
        row := lv.GetNext()
        if row {
            app["rules"].Delete(keys[row])
            app["dirty"] := true
            d.Destroy()
            RefreshRules()
            SetNotice("규칙을 삭제했습니다. 저장 버튼을 눌러 보관하세요.")
        }
    }
}

VisualKeyName(code) {
    switch code {
        case "1D", "11D": return "Ctrl"
        case "2A", "36": return "Shift"
        case "15B", "15C": return "Win"
        case "38", "138": return "Alt"
        case "0F": return "Tab"
        case "0E": return "Backspace"
        case "1C": return "Enter"
        case "3A": return "Caps Lock"
        case "39": return "Space"
        case "28": return "'"
        case "29": return Chr(96)
        case "2B": return Chr(92)
        default: return KeyLabel(code)
    }
}
VisualSelect(code, *) {
    global app
    app["visualSelected"] := code
    PaintKeyboard()
}
PaintKeyboard() {
    global app
    if !app.Has("keyControls") || !app.Has("visualActionDD")
        return
    chosen := app["visualSelected"]
    for code, ctrl in app["keyControls"] {
        mapped := VisualRules().Has(code)
        color := code = app["visualPulse"] ? "69D2B4" : code = chosen ? "82B5FF" : mapped ? "C7B5F2" : "FFFFFF"
        if app["keyColors"][code] != color {
            app["keyColors"][code] := color
            ctrl.Opt("Background" color)
            DllCall("RedrawWindow", "Ptr", ctrl.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x105)
        }
    }
    app["visualTitle"].Text := "선택 · " VisualKeyName(chosen)
    rules := VisualRules()
    dst := rules.Has(chosen) ? rules[chosen] : chosen
    for i, action in app["visualActions"]
        if action = dst {
            app["visualActionDD"].Choose(i)
            break
        }
}
ApplyVisual(*) {
    global app
    StopMode()
    code := app["visualSelected"]
    VisualRules()[code] := app["visualActions"][app["visualActionDD"].Value]
    app["dirty"] := true
    RefreshRules()
    SetNotice("키 규칙을 변경했습니다. 저장 버튼을 눌러 보관하세요.")
}
RestoreVisual(*) {
    global app
    StopMode()
    code := app["visualSelected"]
    rules := VisualRules()
    if rules.Has(code) {
        rules.Delete(code)
        app["dirty"] := true
        RefreshRules()
    }
    SetNotice("선택 키를 기본 동작으로 복원했습니다.")
}
SimulateVisual(*) {
    global app
    code := app["visualSelected"]
    rules := VisualRules()
    dst := rules.Has(code) ? rules[code] : code
    PulseVisual(code)
    SetNotice("모의 입력 · " VisualKeyName(code) " → " ActionLabel(dst) " · Windows에는 키를 보내지 않았습니다.")
}

PulseVisual(code) {
    global app
    app["visualPulse"] := code
    PaintKeyboard()
    SetTimer(ClearVisualPulse, -500)
}
ClearVisualPulse() {
    global app
    app["visualPulse"] := ""
    PaintKeyboard()
}
