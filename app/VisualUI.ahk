BuildUI() {
    global app
    global studioStyles := Map(), studioHover := 0
    OnMessage(0x2B, DrawStudioControl, 10)
    g := Gui("-MaximizeBox", "Key Harbor 0.4.1 · 키보드 작업실")
    app["gui"] := g
    g.BackColor := "EAF0F5"
    g.MarginX := 0, g.MarginY := 0
    g.OnEvent("Close", CloseStudio)
    g.AddText("x0 y0 w1028 h72 Background14243A")
    iconPath := A_ScriptDir "\KeyHarbor.ico"
    if FileExist(iconPath) {
        TraySetIcon(iconPath)
        g.AddPicture("x18 y10 w50 h50", iconPath)
        icon := LoadPicture(iconPath, "Icon1 w32 h32", &iconType)
        if icon {
            DllCall("SendMessage", "Ptr", g.Hwnd, "UInt", 0x80, "Ptr", 0, "Ptr", icon, "Ptr")
            DllCall("SendMessage", "Ptr", g.Hwnd, "UInt", 0x80, "Ptr", 1, "Ptr", icon, "Ptr")
        }
    }
    g.SetFont("s15 Bold cFFFFFF", "Segoe UI")
    g.AddText("x74 y15 w170 h38 Background14243A +0x200", "Key Harbor 0.4.1")
    g.SetFont("s10 cB9CBE5")
    app["keyboardTab"] := StudioButton(g, "x250 y19 w110 h34", "키보드", "68DBC0", "18263D", (*) => ShowDevicePage("keyboard"))
    app["mouseTab"] := StudioButton(g, "x370 y19 w110 h34", "마우스", "31455D", "F1F6FA", (*) => ShowDevicePage("mouse"))
    g.SetFont("s10 Bold cE0E9F5")
    app["stateText"] := g.AddText("x704 y20 w296 h32 Background263E60 +Center +0x200", "●  매핑 일시 중지")
    g.SetFont("s9 Bold c465D75")
    g.AddText("x28 y86 w410 h22", "키보드")
    g.AddText("x486 y86 w225 h22", "프로필")
    StudioButton(g, "x744 y82 w256 h24", "사용자 / 프로필 관리", "DCE6F4", "24456D", OpenProfileMenu)
    g.SetFont("s10 c20344C")
    app["deviceDD"] := g.AddDropDownList("x28 y111 w440 Choose1")
    app["deviceDD"].OnEvent("Change", DeviceChanged)
    app["profileDD"] := g.AddDropDownList("x486 y111 w240 Choose1")
    app["profileDD"].OnEvent("Change", SwitchProfile)
    StudioButton(g, "x744 y109 w120 h32", "장치", "DCE6F4", "24456D", OpenDeviceMenu)
    StudioButton(g, "x874 y109 w126 h32", "설정", "DCE6F4", "24456D", OpenSettingsMenu)
    app["deviceStatus"] := g.AddText("x28 y145 w972 h20 c465D75", "")
    g.SetFont("s13 Bold c203756")
    g.AddText("x28 y170 w130 h26", "키 배치")
    g.SetFont("s9 c20344C", "Segoe UI")
    app["layerView"] := g.AddDropDownList("x165 y168 w170 Choose1", ["기본 레이어","Fn 레이어"])
    app["layerView"].OnEvent("Change", ChangeLayerView)
    StudioButton(g, "x348 y167 w130 h26", "Fn 키 설정", "DCE6F4", "24456D", LayerSettings)
    app["mouseButton"] := StudioButton(g, "x488 y167 w150 h26", "스크롤 설정", "DCE6F4", "24456D", MouseSettings)
    g.SetFont("s9 c465D75")
    g.AddText("x650 y173 w65 h22", "배열")
    app["layoutView"] := g.AddDropDownList("x716 y168 w140 Choose2", ["기본 배열","TKL 배열","풀사이즈 배열"])
    app["layoutView"].OnEvent("Change", RenderKeyboardLayout)
    g.AddText("x865 y173 w135 h22 +Right", "선택 · 매핑됨")
    g.AddText("x20 y203 w988 h238 Background1D3048")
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
        x := 32.0, y := 210 + (rowIndex - 1) * 38
        for item in StrSplit(row, " ") {
            parts := StrSplit(item, ":")
            code := parts[1], units := parts.Length > 1 ? Float(parts[2]) : 1
            width := Round(units * 64)
            if code != "_" {
                g.SetFont("s10 Norm c20344C", "Segoe UI")
                key := StudioControl(g, "x" Round(x) " y" y " w" (width - 5) " h33", VisualKeyName(code), "EAF2F8", "20344C", "1D3048", VisualSelect.Bind(code))
                app["keyControls"][code] := key
                app["keyColors"][code] := "EAF2F8"
            }
            x += width
        }
    }
    app["layoutRows"] := rows
    app["navControls"] := Map()
    nav := [["152",0,1],["147",1,1],["149",2,1],["153",0,2],["14F",1,2],["151",2,2],
        ["148",1,4],["14B",0,5],["150",1,5],["14D",2,5]]
    for item in nav {
        code := item[1]
        g.SetFont("s9 Norm c20344C", "Segoe UI")
        key := StudioControl(g, "x825 y210 w50 h33", VisualKeyName(code), "EAF2F8", "20344C", "1D3048", VisualSelect.Bind(code))
        app["keyControls"][code] := key
        app["keyColors"][code] := "EAF2F8"
        app["navControls"][code] := item
    }
    app["numControls"] := Map()
    num := [["45",0,1,1,1],["135",1,1,1,1],["37",2,1,1,1],["4A",3,1,1,1],
        ["47",0,2,1,1],["48",1,2,1,1],["49",2,2,1,1],["4E",3,2,1,2],
        ["4B",0,3,1,1],["4C",1,3,1,1],["4D",2,3,1,1],
        ["4F",0,4,1,1],["50",1,4,1,1],["51",2,4,1,1],["11C",3,4,1,2],
        ["52",0,5,2,1],["53",2,5,1,1]]
    for item in num {
        code := item[1]
        g.SetFont("s9 Norm c20344C", "Segoe UI")
        key := StudioControl(g, "x825 y210 w40 h33", VisualKeyName(code), "EAF2F8", "20344C", "1D3048", VisualSelect.Bind(code))
        app["keyControls"][code] := key
        app["keyColors"][code] := "EAF2F8"
        app["numControls"][code] := item
    }
    RenderKeyboardLayout()
    BuildKeycodePanel(g)
    StudioButton(g, "x344 y708 w150 h36", "기본 동작 복원", "E6ECF5", "24456D", RestoreVisual)
    ; Keep the rule list for editing and automated checks. The menu opens its own view.
    app["list"] := g.AddListView("x0 y0 w10 h10 Hidden", ["입력","동작"])
    StudioButton(g, "x28 y708 w152 h36", "물리 키 확인", "DCE6F4", "24456D", ToggleCapture)
    StudioButton(g, "x190 y708 w140 h36", "모의 입력", "DCE6F4", "24456D", SimulateVisual)
    StudioButton(g, "x650 y708 w140 h36", "저장", "DCE6F4", "24456D", SaveProfile)
    app["toggle"] := StudioButton(g, "x800 y708 w200 h36", "매핑 시작", "087D73", "FFFFFF", ToggleMapping)
    g.SetFont("s9 c465D75", "Segoe UI")
    app["notice"] := g.AddText("x28 y752 w770 h36", "키보드 연결 없이 편집할 수 있습니다. 키를 선택하고 아래 키코드를 누르세요.")
    app["updateButton"] := StudioButton(g, "x810 y750 w190 h32", "업데이트 가능", "087D73", "FFFFFF", InstallAvailableUpdate)
    app["updateButton"].Visible := false
    app["keyboardPageControls"] := []
    for hwnd, ctrl in g {
        ctrl.GetPos(, &y)
        if y >= 165 && y < 748
            app["keyboardPageControls"].Push(ctrl)
    }
    app["sharedKeyboardHeader"] := []
    for hwnd, ctrl in g {
        ctrl.GetPos(, &y)
        if y >= 80 && y < 165
            app["sharedKeyboardHeader"].Push(ctrl)
    }
    BuildMousePage(g)
    app["devicePage"] := "keyboard"
    if !A_Args.Length && FileExist(A_ScriptDir "\KeyHarborStudio.exe")
        g.Show("Hide w1028 h800")
    else
        g.Show("w1028 h800")
    UpdateProfiles()
    RefreshRules()
    UpdateMouseButton()
    if A_Args.Length || !FileExist(A_ScriptDir "\KeyHarborStudio.exe")
        StartStudioInteraction()
}
BuildMousePage(g) {
    global app
    app["mousePageControls"] := []
    before := Map()
    for hwnd, ctrl in g
        before[hwnd] := true
    g.SetFont("s15 Bold c20344C", "Segoe UI")
    g.AddText("x28 y101 w650 h36", "마우스 설정")
    g.SetFont("s10 c465D75")
    g.AddText("x28 y139 w900 h24", "Windows 사용자 전체에 적용 · 키보드 매핑과 독립적으로 동작")
    g.AddText("x20 y168 w988 h526 BackgroundF6F8FB")
    g.AddText("x34 y184 w300 h494 Background14243A")
    g.SetFont("s16 Bold cFFFFFF", "Segoe UI")
    g.AddText("x54 y208 w260 h38 Background14243A", "마우스")
    g.SetFont("s10 cB9CBE5")
    g.AddText("x54 y255 w260 h105 Background14243A", "휠 속도와 방향을 조정합니다. 설정은 앱이 실행되는 동안 모든 앱에 적용됩니다.")
    g.SetFont("s10 cB9CBE5")
    g.AddText("x54 y414 w260 h24 Background14243A", "현재 편집 배율")
    g.SetFont("s24 Bold c68DBC0")
    app["speedSummary"] := g.AddText("x54 y444 w260 h55 Background14243A", "100%")
    g.SetFont("s9 cB9CBE5")
    g.AddText("x54 y562 w260 h75 Background14243A", "저장 버튼을 누르면 적용됩니다. 기본값은 100%이며 방향 반전은 꺼짐입니다.")
    g.SetFont("s13 Bold c20344C")
    g.AddText("x368 y194 w600 h30 BackgroundF6F8FB", "스크롤 속도")
    g.SetFont("s10 c465D75")
    g.AddText("x368 y230 w580 h28 BackgroundF6F8FB", "세로와 가로 휠에 같은 배율을 적용합니다.")
    app["speedSlider"] := g.AddSlider("x368 y266 w480 h38 Range25-200 TickInterval25", 100)
    app["speedSlider"].OnEvent("Change", ScrollSpeedChanged)
    app["speedLabel"] := g.AddText("x864 y270 w110 h30 BackgroundF6F8FB", "100%")
    g.AddText("x368 y315 w580 h2 BackgroundDCE6F4")
    g.SetFont("s12 Bold c20344C")
    g.AddText("x368 y340 w350 h28 BackgroundF6F8FB", "세로 스크롤 반전")
    g.AddText("x368 y426 w350 h28 BackgroundF6F8FB", "가로 스크롤 반전")
    g.SetFont("s9 c465D75")
    g.AddText("x368 y371 w390 h24 BackgroundF6F8FB", "위아래 방향을 바꿉니다.")
    g.AddText("x368 y457 w390 h24 BackgroundF6F8FB", "좌우 방향을 바꿉니다.")
    app["verticalSwitch"] := StudioButton(g, "x820 y350 w140 h36", "OFF", "DCE6F4", "24456D", (*) => ToggleMousePage("vertical"))
    app["horizontalSwitch"] := StudioButton(g, "x820 y436 w140 h36", "OFF", "DCE6F4", "24456D", (*) => ToggleMousePage("horizontal"))
    StudioButton(g, "x368 y708 w180 h36", "기본값 복원", "DCE6F4", "24456D", ResetMouseDraft)
    StudioButton(g, "x800 y708 w200 h36", "마우스 설정 저장", "087D73", "FFFFFF", SaveMousePage)
    for hwnd, ctrl in g {
        if !before.Has(hwnd) {
            app["mousePageControls"].Push(ctrl)
            ctrl.Visible := false
        }
    }
}
ShowDevicePage(page) {
    global app
    StopVisualCapture()
    if app["devicePage"] = page
        return
    if page = "mouse" {
        app["keyboardVisibility"] := Map()
        for ctrl in app["keyboardPageControls"] {
            app["keyboardVisibility"][ctrl.Hwnd] := ctrl.Visible
            ctrl.Visible := false
        }
        for ctrl in app["sharedKeyboardHeader"]
            ctrl.Visible := false
        app["speedSlider"].Value := app["scrollSpeed"]
        ScrollSpeedChanged()
        app["mouseDraftV"] := app["mouseReverse"]
        app["mouseDraftH"] := app["mouseReverseHorizontal"]
        for ctrl in app["mousePageControls"]
            ctrl.Visible := true
        PaintMouseSwitches()
    } else {
        for ctrl in app["sharedKeyboardHeader"]
            ctrl.Visible := true
        for ctrl in app["mousePageControls"]
            ctrl.Visible := false
        for ctrl in app["keyboardPageControls"]
            ctrl.Visible := app["keyboardVisibility"][ctrl.Hwnd]
    }
    app["notice"].Text := page = "mouse" ? "마우스 설정은 저장 후 앱이 실행되는 동안 적용됩니다." : "키보드 연결 없이 편집할 수 있습니다. 키를 선택하고 아래 키코드를 누르세요."
    app["devicePage"] := page
    StudioColor(app["keyboardTab"], page = "keyboard" ? "68DBC0" : "31455D", page = "keyboard" ? "18263D" : "F1F6FA")
    StudioColor(app["mouseTab"], page = "mouse" ? "68DBC0" : "31455D", page = "mouse" ? "18263D" : "F1F6FA")
}
ToggleMousePage(axis) {
    global app
    if axis = "vertical"
        app["mouseDraftV"] := !app["mouseDraftV"]
    else
        app["mouseDraftH"] := !app["mouseDraftH"]
    PaintMouseSwitches()
}
PaintMouseSwitches() {
    global app
    for pair in [[app["verticalSwitch"],app["mouseDraftV"]],[app["horizontalSwitch"],app["mouseDraftH"]]] {
        pair[1].Text := pair[2] ? "ON" : "OFF"
        StudioColor(pair[1], pair[2] ? "68DBC0" : "DCE6F4", "24456D")
    }
}
ScrollSpeedChanged(*) {
    global app
    app["speedLabel"].Text := app["speedSlider"].Value "%"
    app["speedSummary"].Text := app["speedSlider"].Value "%"
}
ResetMouseDraft(*) {
    global app
    app["speedSlider"].Value := 100
    ScrollSpeedChanged()
    app["mouseDraftV"] := false
    app["mouseDraftH"] := false
    PaintMouseSwitches()
}
SaveMousePage(*) {
    global app, HarborData
    app["scrollSpeed"] := app["speedSlider"].Value
    IniWrite(app["scrollSpeed"], HarborData "\Settings.ini", "Mouse", "ScrollSpeed")
    app["mouseReverse"] := app["mouseDraftV"]
    app["mouseReverseHorizontal"] := app["mouseDraftH"]
    IniWrite(app["mouseReverse"], HarborData "\Settings.ini", "Mouse", "ReverseVertical")
    IniWrite(app["mouseReverseHorizontal"], HarborData "\Settings.ini", "Mouse", "ReverseHorizontal")
    if app.Has("wheelRemainders")
        app["wheelRemainders"]["v"] := 0, app["wheelRemainders"]["h"] := 0
    UpdateMouseButton()
    SetNotice("마우스 설정을 저장했습니다.")
}
CloseStudio(*) {
    global app
    app["gui"].Hide()
}
ShowStudio(*) {
    global app
    if FileExist(A_ScriptDir "\KeyHarborStudio.exe") {
        try {
            Run('"' A_ScriptDir '\KeyHarborStudio.exe" ' DllCall("GetCurrentProcessId", "UInt"))
            return
        } catch as e {
            SetNotice("새 화면을 열지 못했습니다. 기본 편집기를 표시합니다.")
        }
    }
    app["gui"].Show()
    WinActivate("ahk_id " app["gui"].Hwnd)
}
ExitHarbor(*) {
    ExitApp()
}
RenderKeyboardLayout(*) {
    global app
    layout := app["layoutView"].Value
    compact := layout = 1
    unit := compact ? 64 : layout = 3 ? 43 : 52
    for rowIndex, row in app["layoutRows"] {
        x := 32.0, y := 210 + (rowIndex-1)*38
        for item in StrSplit(row, " ") {
            parts := StrSplit(item, ":")
            code := parts[1], width := Round((parts.Length > 1 ? Float(parts[2]) : 1)*unit)
            if code != "_" {
                app["keyControls"][code].Move(Round(x), y, width-5, 33)
            }
            x += width
        }
    }
    for code, item in app["navControls"] {
        ctrl := app["keyControls"][code]
        ctrl.Move(layout = 3 ? 690+item[2]*42 : 825+item[2]*58, 210+item[3]*38, layout = 3 ? 37 : 53, 33)
        ctrl.Visible := !compact
    }
    for code, item in app["numControls"] {
        ctrl := app["keyControls"][code]
        ctrl.Move(821+item[2]*44, 210+item[3]*38, item[4]*44-5, item[5]*38-5)
        ctrl.Visible := layout = 3
    }
    if compact && app["navControls"].Has(app["visualSelected"])
        app["visualSelected"] := "3A"
    if layout != 3 && app["numControls"].Has(app["visualSelected"])
        app["visualSelected"] := "3A"
    if app.Has("visualTitle")
        PaintKeyboard()
}
StudioButton(g, options, label, bg, fg, callback) {
    g.SetFont("s10 Bold c" fg, "Segoe UI")
    return StudioControl(g, options, label, bg, fg, "EAF0F5", callback)
}
RoundStudioControl(ctrl, radius) {
    rect := Buffer(16)
    if !DllCall("GetWindowRect", "Ptr", ctrl.Hwnd, "Ptr", rect)
        return
    width := NumGet(rect, 8, "Int") - NumGet(rect, 0, "Int")
    height := NumGet(rect, 12, "Int") - NumGet(rect, 4, "Int")
    region := DllCall("CreateRoundRectRgn", "Int", 0, "Int", 0, "Int", width+1, "Int", height+1, "Int", radius, "Int", radius, "Ptr")
    if region && !DllCall("SetWindowRgn", "Ptr", ctrl.Hwnd, "Ptr", region, "Int", true)
        DllCall("DeleteObject", "Ptr", region)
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
        case "45": return "Num"
        case "135": return "Num /"
        case "37": return "Num *"
        case "4A": return "Num -"
        case "4E": return "Num +"
        case "11C": return "Num ↵"
        case "47", "48", "49", "4B", "4C", "4D", "4F", "50", "51", "52", "53":
            return Map("47","Num 7","48","Num 8","49","Num 9","4B","Num 4","4C","Num 5","4D","Num 6","4F","Num 1","50","Num 2","51","Num 3","52","Num 0","53","Num .")[code]
        case "1D": return "Left Ctrl"
        case "2A": return "Left Shift"
        case "36": return "Right Shift"
        case "15B": return "Left Win"
        case "15C": return "Right Win"
        case "38": return "Left Alt"
        case "138": return "Right Alt"
        case "11D": return "Right Ctrl"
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
    StopVisualCapture()
    app["visualSelected"] := code
    PaintKeyboard()
    ArmVisualCapture(code)
}
PaintKeyboard() {
    global app
    if !app.Has("keyControls") || !app.Has("visualTitle")
        return
    chosen := app["visualSelected"]
    for code, ctrl in app["keyControls"] {
        rules := VisualRules()
        mapped := rules.Has(code)
        dst := mapped ? rules[code] : code
        mapped := mapped && dst != code
        label := VisualOutputName(dst)
        physical := mapped ? VisualKeyName(code) : ""
        StudioKeyLabel(ctrl, label, physical)
        color := app.Has("dragHover") && code = app["dragHover"] ? "68DBC0" : code = app["visualPulse"] ? "69D2B4" : code = chosen ? "76D9C6" : mapped ? "A9DDD3" : "EAF2F8"
        if app["keyColors"][code] != color {
            app["keyColors"][code] := color
            StudioColor(ctrl, color, "20344C")
        }
    }
    rules := VisualRules()
    dst := rules.Has(chosen) ? rules[chosen] : chosen
    app["visualTitle"].Text := VisualKeyName(chosen) "  →  " ActionLabel(dst)
}
VisualOutputName(dst) {
    if InStr(dst, "+") {
        label := ""
        for part in StrSplit(dst, "+")
            label .= (label = "" ? "" : " + ") VisualOutputName(part)
        return label
    }
    if dst = "BLOCK" || dst = "HANGUL" || dst = "START"
        return ActionLabel(dst)
    return VisualKeyName(dst)
}
StudioKeyLabel(ctrl, label, physical) {
    global studioStyles
    style := studioStyles[ctrl.Hwnd]
    if style.Has("physical") && style["physical"] = physical && ctrl.Text = label
        return
    style["physical"] := physical
    ctrl.Text := label
    DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", false)
}
ApplyVisualAction(code, dst) {
    global app
    StopVisualCapture()
    StopMode()
    app["visualSelected"] := code
    VisualRules()[code] := dst
    app["dirty"] := true
    RefreshRules()
    SetNotice("키 규칙을 변경했습니다. 저장 버튼을 눌러 보관하세요.")
}
RestoreVisual(*) {
    global app
    StopVisualCapture()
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

BuildKeycodePanel(g) {
    global app
    g.AddText("x20 y451 w988 h248 Background14243A")
    g.SetFont("s10 Bold cEAF2F8", "Segoe UI")
    g.AddText("x34 y459 w170 h23 Background14243A", "키코드")
    app["visualTitle"] := g.AddText("x210 y459 w780 h23 Background14243A", "Caps Lock")
    app["dragActions"] := Map()
    app["codeGroups"] := Map()
    app["groupButtons"] := Map()
    groups := [
        ["기본 키", "01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F 10 11 12 13 14 15 16 17 18 19 1A 1B 1C 1E 1F 20 21 22 23 24 25 26 27 28 29 2B 2C 2D 2E 2F 30 31 32 33 34 35 39 3A"],
        ["보조 키", "1D 11D 38 138 2A 36 15B 15C 3A"],
        ["이동 키", "147 148 149 14B 14D 14F 150 151 152 153"],
        ["기능 키", "3B 3C 3D 3E 3F 40 41 42 43 44 57 58"],
        ["숫자 패드", "45 135 37 4A 47 48 49 4E 4B 4C 4D 4F 50 51 11C 52 53"],
        ["특수 동작", "HANGUL START BLOCK"]
    ]
    for index, group in groups {
        label := group[1]
        button := StudioButton(g, "x34 y" (486+(index-1)*33) " w160 h29", label, "30455D", "EAF2F8", SelectCodeGroup.Bind(label))
        app["groupButtons"][label] := button
        controls := []
        for i, code in StrSplit(group[2], " ") {
            x := 210 + Mod(i-1, 12)*65
            y := 487 + Floor((i-1)/12)*41
            g.SetFont("s9 Norm cEAF2F8", "Segoe UI")
            labelText := code = "HANGUL" || code = "START" ? ActionLabel(code) : (code = "BLOCK" ? "비활성" : VisualKeyName(code))
            ctrl := StudioControl(g, "x" x " y" y " w60 h36", labelText, "30455D", "EAF2F8", "14243A", PaletteClick.Bind(code))
            app["dragActions"][ctrl.Hwnd] := code
            controls.Push(ctrl)
            ctrl.Visible := index = 1
        }
        app["codeGroups"][label] := controls
    }
    SelectCodeGroup("기본 키")
}
SelectCodeGroup(label, *) {
    global app
    for name, controls in app["codeGroups"] {
        for ctrl in controls
            ctrl.Visible := name = label
        button := app["groupButtons"][name]
        StudioColor(button, name = label ? "236C70" : "30455D", "EAF2F8")
        DllCall("RedrawWindow", "Ptr", button.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x105)
    }
}
