#Requires AutoHotkey v2.0
#SingleInstance Off
#Include Lib\AutoHotInterception.ahk
#Include Updater.ahk
Persistent

; Production launches share a per-user session lock across installation paths.
; Test and preview modes remain isolated.
global harborMainMutex := 0
if !A_Args.Length {
    harborMainMutex := DllCall("CreateMutexW", "Ptr", 0, "Int", false, "Str", "Local\KeyHarbor.Main." A_UserName, "Ptr")
    mutexError := A_LastError
    if !harborMainMutex
        ExitApp(1)
    if mutexError = 183 {
        previousHidden := A_DetectHiddenWindows
        DetectHiddenWindows(true)
        Loop 20 {
            for hwnd in WinGetList("ahk_class AutoHotkeyGUI") {
                if DllCall("GetPropW", "Ptr", hwnd, "Str", "KeyHarbor.MainWindow", "Ptr") {
                    if DllCall("GetPropW", "Ptr", hwnd, "Str", "KeyHarbor.Modern", "Ptr")
                        PostMessage(0x8052, 0, 0, , "ahk_id " hwnd)
                    else {
                        DllCall("ShowWindow", "Ptr", hwnd, "Int", 9)
                        try WinActivate("ahk_id " hwnd)
                    }
                    DetectHiddenWindows(previousHidden)
                    ExitApp()
                }
            }
            Sleep(100)
        }
        DetectHiddenWindows(previousHidden)
        ExitApp()
    }
}

class TestInterception {
    __New() {
        this.events := []
        this.handles := Map(1,"test-one",2,"test-two")
    }
    GetDeviceList() {
        result := Map()
        for id, handle in this.handles
            result[id] := {IsMouse:false, Handle:handle}
        return result
    }
    SendKeyEvent(id, code, state) {
        this.events.Push([id,code,state])
    }
    UnsubscribeKey(id, code) {
    }
}
global HarborData := EnvGet("LOCALAPPDATA") "\KeyHarbor"
global agentTest := A_Args.Length && A_Args[1] = "--agent-test" && EnvGet("KEYHARBOR_TEST_MODE") = "1"
DirCreate(HarborData)
global app := Map()
app["ahi"] := 0
app["devices"] := Map()
app["device"] := 0
app["handle"] := ""
app["mode"] := "off"
app["routes"] := Map()
app["counts"] := Map()
app["physical"] := Map()
app["capture"] := Map()
app["editorCapture"] := false
app["dirty"] := false
app["profiles"] := Map()
app["profile"] := ""
app["rules"] := Map()
app["keys"] := Map()
app["demo"] := false
app["rawDevices"] := Map()
app["rawHandles"] := Map()
app["subscriptions"] := []
app["available"] := Map()
app["selected"] := ""
app["sessions"] := Map()
app["captureId"] := 0
app["rawCaptureHandle"] := 0
app["globalCapsDown"] := false
app["imeMethod"] := IniRead(HarborData "\Settings.ini", "IME", "Method", "VK15")
if !InStr("|VK15|RALT|SHIFTSPACE|", "|" app["imeMethod"] "|")
    app["imeMethod"] := "VK15"
app["globalCapsAllowed"] := IniRead(HarborData "\Settings.ini", "IME", "GlobalCaps", "0") = "1"
app["mouseReverse"] := IniRead(HarborData "\Settings.ini", "Mouse", "ReverseVertical", "0") = "1"
app["mouseReverseHorizontal"] := IniRead(HarborData "\Settings.ini", "Mouse", "ReverseHorizontal", "0") = "1"
app["scrollSpeed"] := ReadScrollSpeed()
app["template"] := DefaultRules()
global profileDir := HarborData "\Profiles"
DirCreate(profileDir)
InitKeys()
if A_Args.Length && A_Args[1] = "--self-test" {
    SelfTest()
    ExitApp()
}
if A_Args.Length && A_Args[1] = "--integration-test" {
    IntegrationTest()
    ExitApp()
}
if A_Args.Length && A_Args[1] = "--probe" {
    ProbeDriver()
    ExitApp()
}
if A_Args.Length && (A_Args[1] = "--preview" || A_Args[1] = "--smoke-test" || A_Args[1] = "--mapping-test" || A_Args[1] = "--background-test")
    app["demo"] := true
LoadProfiles()
if app["demo"] {
    app["devices"]["A:preview"] := Map("name","미리보기 키보드","kind","A","handle","preview","rules",DefaultRules())
    app["selected"] := "A:preview"
}
BuildUI()
if !A_Args.Length {
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Key Harbor 열기", ShowStudio)
    A_TrayMenu.Add()
    A_TrayMenu.Add("Key Harbor 완전 종료", ExitHarbor)
    A_TrayMenu.Default := "Key Harbor 열기"
    A_TrayMenu.ClickCount := 1
    OnMessage(0x8051, UpdateExitRequest)
    OnMessage(0x8052, (*) => ShowStudio())
}
if harborMainMutex
    DllCall("SetPropW", "Ptr", app["gui"].Hwnd, "Str", "KeyHarbor.MainWindow", "Ptr", 1)
if agentTest
    app["gui"].Hide()
if !app["demo"]
    RegisterRaw()
RefreshDevices()
OnExit(Shutdown)
if !A_Args.Length || agentTest {
    if !StartWheelHook()
        SetNotice("마우스 반전을 시작하지 못했습니다. 앱을 다시 실행하세요.")
}
if !app["demo"] && (!A_Args.Length || agentTest)
    SetTimer(ProcessAgentRequests, 1000)
if !A_Args.Length {
    if FileExist(A_ScriptDir "\KeyHarborStudio.exe") {
        DllCall("SetPropW", "Ptr", app["gui"].Hwnd, "Str", "KeyHarbor.Modern", "Ptr", 1)
        app["gui"].Hide()
        ShowStudio()
    }
    StartUpdateChecks()
    if IniRead(HarborData "\Settings.ini", "Mapping", "AutoStart", "0") = "1"
        SetTimer(AgentAutoStart, -150)
    else if app["globalCapsAllowed"]
        SetTimer(StartAutomaticCaps, -100)
}
if A_Args.Length && A_Args[1] = "--ime-settings"
    SetTimer(ImeSettings, -300)
; Device notifications stop mappings on hardware changes. IDs are resolved on start.
if A_Args.Length && (A_Args[1] = "--smoke-test" || A_Args[1] = "--gui-test")
    SetTimer(SmokeTest, -1000)
if A_Args.Length && A_Args[1] = "--mapping-test"
    SetTimer(MappingTest, -100)
if A_Args.Length && A_Args[1] = "--editor-test"
    SetTimer(OfflineEditorTest, -100)
if A_Args.Length && A_Args[1] = "--update-test"
    SetTimer(UpdateButtonTest, -100)
if A_Args.Length && A_Args[1] = "--device-page-test"
    SetTimer(DevicePageTest, -100)
if A_Args.Length && A_Args[1] = "--background-test"
    SetTimer(BackgroundTest, -100)
return

BackgroundTest() {
    global app
    try {
        app["dryEvents"] := []
        app["mouseReverse"] := true
        ; Exercise window lifecycle without registering system-wide test hotkeys.
        app["mode"] := "global"
        CloseStudio()
        AssertTest(!DllCall("IsWindowVisible", "Ptr", app["gui"].Hwnd), "window hidden")
        AssertTest(app["mode"] = "global" && WheelTransformEnabled(), "background mapping and wheel")
        ShowStudio()
        AssertTest(DllCall("IsWindowVisible", "Ptr", app["gui"].Hwnd), "window restored")
        AssertTest(app["mode"] = "global" && app["mouseReverse"], "settings retained")
        app["mode"] := "off"
        FileAppend("Background lifecycle test passed`n", "*")
        ExitApp(0)
    } catch as e {
        FileAppend("Background lifecycle test failed: " e.Message "`n", "*")
        ExitApp(1)
    }
}

DevicePageTest() {
    global app
    try {
        ShowDevicePage("mouse")
        AssertTest(app["devicePage"] = "mouse", "mouse tab")
        old := app["mouseDraftV"]
        ToggleMousePage("vertical")
        AssertTest(app["mouseDraftV"] != old, "mouse switch")
        app["speedSlider"].Value := 150
        ScrollSpeedChanged()
        SaveMousePage()
        AssertTest(app["scrollSpeed"] = 150 && ReadScrollSpeed() = 150, "speed persistence")
        ResetMouseDraft()
        SaveMousePage()
        AssertTest(app["scrollSpeed"] = 100 && !app["mouseReverse"] && !app["mouseReverseHorizontal"], "mouse reset")
        ShowDevicePage("keyboard")
        AssertTest(app["devicePage"] = "keyboard", "keyboard tab")
        FileAppend("Device page test passed`n", "*")
        ExitApp(0)
    } catch as e {
        FileAppend("Device page test failed: " e.Message "`n", "*")
        ExitApp(1)
    }
}

UpdateButtonTest() {
    global app
    path := A_Temp "\KeyHarborButtonTest-" DllCall("GetCurrentProcessId", "UInt") ".txt"
    try {
        AssertTest(!app["updateButton"].Visible, "initially hidden")
        FileAppend("new|0.3.4", path, "UTF-8-RAW")
        app["updateCheck"] := Map("path",path,"pid",2147483647,"manual",false)
        PollUpdateCheck()
        AssertTest(app["updateButton"].Visible && app["availableVersion"] = "0.3.4", "new release shown")
        FileAppend("current", path, "UTF-8-RAW")
        app["updateCheck"] := Map("path",path,"pid",2147483647,"manual",false)
        PollUpdateCheck()
        AssertTest(!app["updateButton"].Visible && !app.Has("availableVersion"), "current hidden")
        FileAppend("Update button test passed`n", "*")
        ExitApp(0)
    } catch as e {
        try FileDelete(path)
        FileAppend("Update button test failed: " e.Message "`n", "*")
        ExitApp(1)
    }
}

OfflineEditorTest() {
    global app, profileDir
    try {
        AssertTest(app["selected"] = "", "offline selection")
        SelectCodeGroup("이동 키")
        AssertTest(app["groupButtons"].Has("이동 키"), "navigation category")
        app["layoutView"].Choose(1), RenderKeyboardLayout()
        app["layoutView"].Choose(2), RenderKeyboardLayout()
        AssertTest(app["navControls"].Has("148"), "TKL arrow key")
        app["layoutView"].Choose(3), RenderKeyboardLayout()
        AssertTest(app["numControls"].Has("4C"), "full-size number pad")
        ApplyVisualAction("3A", "138")
        AssertTest(app["template"]["3A"] = "138", "offline assignment")
        AssertTest(app["keyControls"]["3A"].Text = "Right Alt", "mapped key label")
        RestoreVisual()
        AssertTest(app["keyControls"]["3A"].Text = "Caps Lock", "restored key label")
        ApplyVisualAction("3A", "138")
        app["viewLayer"] := true
        PaintKeyboard()
        AssertTest(app["keyControls"]["3A"].Text = "Caps Lock", "independent layer label")
        ApplyVisualAction("3A", "1D+30")
        AssertTest(app["keyControls"]["3A"].Text = "Left Ctrl + B", "chord label")
        RestoreVisual()
        app["viewLayer"] := false
        PaintKeyboard()
        AssertTest(app["keyControls"]["3A"].Text = "Right Alt", "base layer preserved")
        SaveProfile()
        path := profileDir "\" app["profile"] ".ini"
        AssertTest(IniRead(path, "Rules", "3A") = "138", "offline save")
        FileAppend("Offline editor test passed`n", "*")
        ExitApp(0)
    } catch as e {
        FileAppend("Offline editor test failed: " e.Message "`n", "*")
        ExitApp(1)
    }
}

ProbeDriver() {
    try {
        if !FileExist(A_ScriptDir "\Lib\x64\interception.dll") || !FileExist(A_ScriptDir "\Lib\AutoHotInterception.dll") {
            FileAppend("Interception library unavailable; Raw Input only`n", "*")
            ExitApp(2)
        }
        ahi := AutoHotInterception()
        list := ahi.GetDeviceList()
        count := 0
        for id, dev in list {
            if !dev.IsMouse && id <= 10 {
                count += 1
                FileAppend("Keyboard " id " | " dev.Handle "`n", "*")
            }
        }
        FileAppend("Keyboard count: " count "`n", "*")
        if !count {
            for handle, path in RawKeyboards()
                FileAppend("Raw Input | " DeviceName(path) " | " path "`n", "*")
            ExitApp(2)
        }
    } catch as e {
        FileAppend("Driver query failed: " e.Message "`n", "*")
        ExitApp(3)
    }
}
SmokeTest() {
    global app
    realGui := A_Args.Length && A_Args[1] = "--gui-test"
    if WinExist("ahk_id " app["gui"].Hwnd) && (realGui || app["list"].GetCount() = 5) {
        FileAppend("GUI smoke test passed`n", "*")
        ExitApp(0)
    }
    FileAppend("GUI smoke test failed`n", "*")
    ExitApp(1)
}

InitKeys() {
    global app
    keys := app["keys"]
    for pair in ["01|Esc","02|1","03|2","04|3","05|4","06|5","07|6","08|7","09|8","0A|9","0B|0","0C|-","0D|=","0E|Backspace","0F|Tab","10|Q","11|W","12|E","13|R","14|T","15|Y","16|U","17|I","18|O","19|P","1A|[","1B|]","1C|Enter","1D|왼쪽 Ctrl","1E|A","1F|S","20|D","21|F","22|G","23|H","24|J","25|K","26|L","27|;","28|apostrophe","29|Grave","2A|왼쪽 Shift","2B|Backslash","2C|Z","2D|X","2E|C","2F|V","30|B","31|N","32|M","33|,","34|.","35|/","36|오른쪽 Shift","38|왼쪽 Alt","39|Space","3A|Caps Lock","3B|F1","3C|F2","3D|F3","3E|F4","3F|F5","40|F6","41|F7","42|F8","43|F9","44|F10","57|F11","58|F12","11D|오른쪽 Ctrl","138|오른쪽 Alt","147|Home","148|위","149|Page Up","14B|왼쪽","14D|오른쪽","14F|End","150|아래","151|Page Down","152|Insert","153|Delete","15B|왼쪽 Windows","15C|오른쪽 Windows"] {
        parts := StrSplit(pair, "|")
        keys[parts[1]] := parts[2]
    }
    for pair in ["45|Num Lock","135|Num /","37|Num *","4A|Num -","4E|Num +","11C|Num Enter",
        "47|Num 7","48|Num 8","49|Num 9","4B|Num 4","4C|Num 5","4D|Num 6",
        "4F|Num 1","50|Num 2","51|Num 3","52|Num 0","53|Num ."] {
        parts := StrSplit(pair, "|")
        keys[parts[1]] := parts[2]
    }
}
DefaultRules() {
    return Map("3A","138","38","1D","15B","38","15C","38","1D+38+39","START")
}
LoadProfiles() {
    global app, profileDir
    for file in FilesInProfiles() {
        try {
            id := RegExReplace(file, "\.ini$")
            path := profileDir "\" file
            name := IniRead(path, "Profile", "Name", "기본")
            user := IniRead(path, "Profile", "User", "로컬 사용자")
            template := ReadRules(path, "Rules")
            if !template.Count && IniRead(path, "Profile", "ExplicitRules", "0") != "1"
                template := DefaultRules()
            if IniRead(path, "Profile", "DeviceCount", "") = "" && !template.Has("1D+38+39") {
                hasStart := false
                for src, dst in template
                    if dst = "START"
                        hasStart := true
                if !hasStart
                    template["1D+38+39"] := "START"
            }
            devices := Map()
            count := Integer(IniRead(path, "Profile", "DeviceCount", "0"))
            Loop count {
                section := "Device" A_Index
                handle := IniRead(path, section, "Handle", "")
                kind := IniRead(path, section, "Kind", "")
                label := IniRead(path, section, "Name", "키보드")
                if handle = "" || (kind != "A" && kind != "R")
                    continue
                devices[kind ":" handle] := Map("name",label,"kind",kind,"handle",handle,"rules",ReadRules(path, section "Rules"))
            }
            app["profiles"][id] := Map("name",name,"user",user,"devices",devices,"template",template,
                "trigger",IniRead(path,"Layer","Trigger",""),"layer",ReadRules(path,"LayerRules"))
        }
    }
    if !app["profiles"].Count {
        id := NewId()
        app["profiles"][id] := Map("name","기본","user","로컬 사용자","devices",Map(),"template",DefaultRules())
        WriteProfile(id)
    }
    selected := IniRead(HarborData "\Settings.ini", "UI", "Profile", "")
    if app["profiles"].Has(selected)
        app["profile"] := selected
    else
        for id in app["profiles"] {
            app["profile"] := id
            break
        }
    LoadWorking()
}
ReadRules(path, section) {
    rules := Map()
    for line in StrSplit(IniRead(path, section,, ""), Chr(10), Chr(13)) {
        pos := InStr(line, "=")
        if pos > 1 {
            src := SubStr(line,1,pos-1), dst := SubStr(line,pos+1)
            if ValidSource(src) && ValidAction(dst)
                rules[src] := dst
        }
    }
    return rules
}
CloneDevices(devices) {
    result := Map()
    for key, dev in devices {
        copy := dev.Clone()
        copy["rules"] := dev["rules"].Clone()
        result[key] := copy
    }
    return result
}
LoadWorking() {
    global app
    p := app["profiles"][app["profile"]]
    app["devices"] := CloneDevices(p["devices"])
    app["template"] := p["template"].Clone()
    app["layer"] := p.Has("layer") ? p["layer"].Clone() : Map()
    app["layerTrigger"] := p.Has("trigger") ? p["trigger"] : ""
    app["viewLayer"] := false
    app["selected"] := ""
    app["rules"] := Map()
    app["dirty"] := false
}
RememberProfile() {
    global app
    IniWrite(app["profile"], HarborData "\Settings.ini", "UI", "Profile")
}
FilesInProfiles() {
    global profileDir
    files := []
    Loop Files profileDir "\*.ini", "F"
        files.Push(A_LoopFileName)
    return files
}
NewId() => A_Now "-" Random(100000,999999)
WriteProfile(id) {
    global app, profileDir
    p := app["profiles"][id], path := profileDir "\" id ".ini"
    temp := path ".tmp"
    if FileExist(temp)
        FileDelete(temp)
    IniWrite(p["name"], temp, "Profile", "Name")
    IniWrite(p["user"], temp, "Profile", "User")
    IniWrite(p["devices"].Count, temp, "Profile", "DeviceCount")
    IniWrite("1", temp, "Profile", "ExplicitRules")
    for src, dst in p["template"]
        IniWrite(dst, temp, "Rules", src)
    IniWrite(p.Has("trigger") ? p["trigger"] : "", temp, "Layer", "Trigger")
    if p.Has("layer")
        for src, dst in p["layer"]
            IniWrite(dst, temp, "LayerRules", src)
    i := 0
    for key, dev in p["devices"] {
        section := "Device" (++i)
        IniWrite(dev["handle"], temp, section, "Handle")
        IniWrite(dev["kind"], temp, section, "Kind")
        IniWrite(dev["name"], temp, section, "Name")
        for src, dst in dev["rules"]
            IniWrite(dst, temp, section "Rules", src)
    }
    FileMove(temp, path, 1)
}
IsArrow(code) => code = "148" || code = "14B" || code = "14D" || code = "150"

ValidSource(src) {
    if !RegExMatch(src, "^[0-9A-F]{2,3}(\+[0-9A-F]{2,3})*$")
        return false
    return true
}
ValidAction(dst) => dst = "HANGUL" || dst = "START" || dst = "BLOCK" || ValidSource(dst)
LastActionKey(dst) => SubStr(dst, InStr(dst, "+", , -1) + 1)
Hex(code) => Format("{:02X}", code)
IsMod(code) => code = "1D" || code = "11D" || code = "38" || code = "138" || code = "2A" || code = "36" || code = "15B" || code = "15C"
Chord(code, down) {
    result := ""
    for mod in ["1D","11D","2A","36","38","138","15B","15C"]
        if mod != code && down.Has(mod)
            result .= mod "+"
    for held in down
        if held != code && !IsMod(held)
            result .= held "+"
    return result code
}
KeyLabel(code) {
    global app
    if InStr(code, "+") {
        names := []
        for part in StrSplit(code, "+")
            names.Push(KeyLabel(part))
        s := ""
        for name in names
            s .= (s = "" ? "" : " + ") name
        return s
    }
    return app["keys"].Has(code) ? app["keys"][code] : "SC " code
}
ActionLabel(dst) {
    if dst = "BLOCK"
        return "키 비활성화"
    if dst = "HANGUL"
        return "한/영 전환"
    if dst = "START"
        return "Windows 시작 메뉴"
    return KeyLabel(dst)
}
#Include HarborMapping.ahk
#Include MouseReverse.ahk
#Include AgentBridge.ahk
#Include StudioInteraction.ahk
#Include VisualUI.ahk
UpdateProfiles() {
    global app
    labels := [], ids := [], chosen := 1
    for id, p in app["profiles"] {
        ids.Push(id), labels.Push(p["user"] " · " p["name"])
        if id = app["profile"]
            chosen := ids.Length
    }
    app["profileIds"] := ids
    app["profileDD"].Delete()
    app["profileDD"].Add(labels)
    app["profileDD"].Choose(chosen)
}
RefreshRules() {
    global app
    UpdateDeviceChoices()
    lv := app["list"]
    lv.Delete()
    app["rowKeys"] := []
    for src, dst in app["rules"] {
        app["rowKeys"].Push(src)
        lv.Add(, KeyLabel(src), ActionLabel(dst))
    }
    PaintKeyboard()
}
UpdateDeviceChoices() {
    global app
    dd := app["deviceDD"], labels := ["가상 키보드 · 오프라인 편집"], ids := [""], chosen := 1
    for key, dev in app["devices"] {
        ids.Push(key), labels.Push(dev["name"] (dev["kind"] = "R" ? " · 감지 전용" : ""))
        if key = app["selected"]
            chosen := ids.Length
    }
    dd.Delete()
    app["deviceIds"] := ids
    dd.Add(labels), dd.Choose(chosen)
    app["selected"] := ids[chosen]
    app["rules"] := app["selected"] = "" ? app["template"] : app["devices"][app["selected"]]["rules"]
    if app["selected"] != "" && app["devices"][app["selected"]]["kind"] = "R"
        app["deviceStatus"].Text := "●  감지 전용 · 전역 Caps Lock은 설정 메뉴에서 허용할 수 있습니다."
    else
        app["deviceStatus"].Text := app["selected"] = "" ? "●  오프라인 편집 · 장치 연결 없이 키 선택과 저장 가능" : "●  프로필 장치 " (ids.Length-1) "개"
}
RequireSelected() {
    global app
    if app["selected"] != ""
        return true
    SetNotice("먼저 연결 버튼으로 키보드를 프로필에 추가하세요.")
    return false
}
SetNotice(msg) {
    global app
    app["notice"].Text := msg
}
CanChange() {
    global app
    StopMode()
    if !app["dirty"]
        return true
    answer := MsgBox("변경 사항을 저장할까요?", "프로필 변경", "YesNoCancel Icon?")
    if answer = "Cancel"
        return false
    if answer = "Yes"
        SaveProfile()
    else
        LoadWorking()
    return true
}
SwitchProfile(*) {
    global app
    id := app["profileIds"][app["profileDD"].Value]
    if id = app["profile"]
        return
    wasActive := app["mode"] = "active" || app["mode"] = "global"
    if !CanChange() {
        UpdateProfiles()
        if wasActive
            ToggleMapping()
        return
    }
    app["profile"] := id
    LoadWorking(), RememberProfile(), RefreshRules()
    if wasActive
        ToggleMapping()
}
ProfileDialog(title, user, name, callback) {
    global app
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", title)
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y18 w100", "사용자 이름")
    u := d.AddEdit("x20 y42 w290", user)
    d.AddText("x20 y80 w100", "프로필 이름")
    n := d.AddEdit("x20 y104 w290", name)
    d.AddButton("x210 y145 w100 Default", "확인").OnEvent("Click", (*) => Done())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w330 h190")
    Done() {
        if Trim(u.Value) = "" || Trim(n.Value) = "" {
            MsgBox("사용자와 프로필 이름을 입력하세요.")
            return
        }
        callback.Call(Trim(u.Value), Trim(n.Value))
        d.Destroy()
    }
}
NewProfile(*) {
    if !CanChange()
        return
    ProfileDialog("새 로컬 프로필", "로컬 사용자", "", CreateProfile)
}
CreateProfile(user, name) {
    global app
    id := NewId()
    app["profiles"][id] := Map("user",user,"name",name,"devices",Map(),"template",DefaultRules())
    WriteProfile(id)
    app["profile"] := id
    LoadWorking()
    RememberProfile()
    UpdateProfiles(), RefreshRules()
}
RenameProfile(*) {
    global app
    StopMode()
    p := app["profiles"][app["profile"]]
    ProfileDialog("프로필 편집", p["user"], p["name"], RenameDone)
}
RenameDone(user, name) {
    global app
    p := app["profiles"][app["profile"]]
    p["user"] := user, p["name"] := name
    WriteProfile(app["profile"])
    UpdateProfiles()
}
DeleteProfile(*) {
    global app, profileDir
    if app["profiles"].Count <= 1 {
        MsgBox("최소 한 개의 프로필이 필요합니다.")
        return
    }
    StopMode()
    if MsgBox("현재 프로필을 삭제할까요?", "프로필 삭제", "YesNo Icon!") != "Yes"
        return
    id := app["profile"]
    FileDelete(profileDir "\" id ".ini")
    app["profiles"].Delete(id)
    for next in app["profiles"] {
        app["profile"] := next
        break
    }
    LoadWorking()
    RememberProfile()
    UpdateProfiles(), RefreshRules()
}
SaveProfile(*) {
    global app
    p := app["profiles"][app["profile"]]
    p["devices"] := CloneDevices(app["devices"])
    p["template"] := app["template"].Clone()
    p["trigger"] := app["layerTrigger"]
    p["layer"] := app["layer"].Clone()
    WriteProfile(app["profile"])
    app["dirty"] := false
    SetNotice("프로필을 로컬에 저장했습니다.")
}
AddRule(*) => RuleDialog("")
EditRule(*) {
    global app
    row := app["list"].GetNext()
    if row
        RuleDialog(app["rowKeys"][row])
}
DeleteRule(*) {
    global app
    row := app["list"].GetNext()
    if !row
        return
    StopMode()
    app["rules"].Delete(app["rowKeys"][row])
    app["dirty"] := true
    RefreshRules()
}
RuleDialog(source, preset := false) {
    global app
    StopMode()
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", "키 매핑 편집")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y18 w340", "입력 키 또는 조합")
    srcCodes := [], srcLabels := [], chosen := 1
    for code, label in app["keys"] {
        srcCodes.Push(code), srcLabels.Push(label)
        if code = source
            chosen := srcCodes.Length
    }
    if InStr(source, "+") {
        srcCodes.Push(source), srcLabels.Push(KeyLabel(source))
        chosen := srcCodes.Length
    }
    src := d.AddDropDownList("x20 y43 w225 Choose" chosen, srcLabels)
    d.AddButton("x255 y42 w105 h27", "직접 감지").OnEvent("Click", StartEditorCapture)
    d.AddText("x20 y85 w340", "출력 동작")
    dstCodes := ["HANGUL","START"], dstLabels := ["한/영 전환","Windows 시작 메뉴"]
    for code, label in app["keys"]
        dstCodes.Push(code), dstLabels.Push(label)
    choice := preset ? 2 : 1
    if source != "" && app["rules"].Has(source) {
        for i, code in dstCodes
            if code = app["rules"][source]
                choice := i
    }
    dst := d.AddDropDownList("x20 y110 w340 Choose" choice, dstLabels)
    d.AddText("x20 y151 w340 h36 c536781", preset ? "제안된 Ctrl + Alt + Space를 바꾸려면 직접 감지를 사용하세요." : "Fn 신호가 보이지 않으면 감지 가능한 조합을 선택하세요.")
    d.AddButton("x250 y195 w110 Default", "적용").OnEvent("Click", ApplyRule)
    d.OnEvent("Close", CloseEditor)
    app["editorResult"] := Captured
    d.Show("w380 h240")
    StartEditorCapture(*) {
        if StartCapture(true)
            d.Minimize()
    }
    Captured(code) {
        srcCodes.Push(code)
        src.Add([KeyLabel(code)])
        src.Choose(srcCodes.Length)
        d.Restore()
        d.Show()
    }
    ApplyRule(*) {
        StopMode()
        newSrc := srcCodes[src.Value], newDst := dstCodes[dst.Value]
        if !ValidSource(newSrc) {
            MsgBox("방향키는 기본 동작을 유지합니다. 다른 입력을 선택하세요.")
            return
        }
        if newSrc != source && app["rules"].Has(newSrc) {
            MsgBox("이 입력에는 이미 매핑이 있습니다. 기존 항목을 편집하세요.")
            return
        }
        if source != "" && app["rules"].Has(source)
            app["rules"].Delete(source)
        app["rules"][newSrc] := newDst
        app["dirty"] := true
        RefreshRules()
        d.Destroy()
    }
    CloseEditor(*) {
        StopMode()
        d.Destroy()
    }
}
RefreshDevices(*) {
    global app
    StopMode()
    available := Map()
    status := ""
    try {
        if !app["demo"] {
            if !FileExist(A_ScriptDir "\Lib\x64\interception.dll") || !FileExist(A_ScriptDir "\Lib\AutoHotInterception.dll") {
                status := "장치별 매핑 라이브러리 없음 · 전역 Caps Lock 사용 가능"
            } else {
                if !app["ahi"]
                    app["ahi"] := AutoHotInterception()
                list := app["ahi"].GetDeviceList()
            for id, dev in list {
                if dev.IsMouse || id > 10 || dev.Handle = ""
                    continue
                key := "A:" dev.Handle
                if available.Has(key) {
                    available[key]["ambiguous"] := true
                    continue
                }
                available[key] := Map("kind","A","handle",dev.Handle,"name",DeviceName(dev.Handle),"id",id,"ambiguous",false)
                }
            }
        }
    } catch as e {
        status := "Interception 조회 실패 · " e.Message " · "
    }
    if !app["demo"] {
        for handle, path in RawKeyboards()
            available["R:" path] := Map("kind","R","handle",path,"name",DeviceName(path),"id",handle,"ambiguous",false)
    }
    app["available"] := available
    if app.Has("deviceStatus") {
        if status != ""
            app["deviceStatus"].Text := status
        else if app["selected"] != "" && app["devices"][app["selected"]]["kind"] = "R"
            app["deviceStatus"].Text := "●  감지 전용 · 전역 Caps Lock 사용은 설정에서 허용"
        else
            app["deviceStatus"].Text := "●  프로필 장치 " app["devices"].Count "개"
    }
}
AddDevice(*) {
    global app
    RefreshDevices()
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", "키보드 연결")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y16 w550 h38", "장치를 선택하세요. Raw Input 장치는 감지 전용입니다. 같은 장치의 HID 컬렉션은 별도로 표시될 수 있습니다.")
    labels := [], keys := []
    for key, dev in app["available"] {
        if dev["ambiguous"]
            continue
        keys.Push(key)
        labels.Push((dev["kind"] = "A" ? "매핑 가능" : "감지 전용") " · " dev["name"] " · " SubStr(dev["handle"], -45))
    }
    if !keys.Length {
        d.Destroy()
        SetNotice("키보드를 찾지 못했습니다. 연결 상태와 드라이버를 확인하세요.")
        return
    }
    choice := d.AddDropDownList("x20 y60 w550 Choose1", labels)
    d.AddButton("x20 y108 w160", "프로필에 추가").OnEvent("Click", Add)
    d.AddButton("x190 y108 w200", "현재 장치 연결 변경").OnEvent("Click", Rebind)
    d.AddButton("x400 y108 w170", "닫기").OnEvent("Click", (*) => d.Destroy())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w590 h160")
    Add(*) {
        key := keys[choice.Value]
        if app["devices"].Has(key) {
            MsgBox("이미 프로필에 연결된 장치입니다.")
            return
        }
        dev := app["available"][key].Clone()
        dev["rules"] := app["template"].Clone()
        app["devices"][key] := dev
        app["selected"] := key, app["dirty"] := true
        d.Destroy(), RefreshRules()
        SetNotice("장치를 추가했습니다. 저장 후 프로필 전체를 적용할 수 있습니다.")
    }
    Rebind(*) {
        if !RequireSelected()
            return
        key := keys[choice.Value], old := app["selected"]
        if key != old && app["devices"].Has(key) {
            MsgBox("이미 프로필에 연결된 장치입니다.")
            return
        }
        rules := app["devices"][old]["rules"]
        dev := app["available"][key].Clone(), dev["rules"] := rules
        app["devices"].Delete(old), app["devices"][key] := dev
        app["selected"] := key, app["dirty"] := true
        d.Destroy(), RefreshRules()
        SetNotice("기존 규칙을 선택한 장치에 연결했습니다. 저장하세요.")
    }
}
RemoveDevice(*) {
    global app
    StopMode()
    if !RequireSelected()
        return
    if MsgBox("선택한 장치와 해당 규칙을 프로필에서 제거할까요?", "장치 해제", "YesNo Icon!") != "Yes"
        return
    app["devices"].Delete(app["selected"])
    app["selected"] := "", app["dirty"] := true
    RefreshRules()
}
DeviceChanged(*) {
    global app
    StopMode()
    if !app["deviceIds"].Length
        return
    key := app["deviceIds"][app["deviceDD"].Value]
    app["selected"] := key
    app["rules"] := key = "" ? app["template"] : app["devices"][key]["rules"]
    RefreshRules()
}
ResolveId(key) {
    global app
    if !app["available"].Has(key) || app["available"][key]["ambiguous"]
        return 0
    return app["available"][key]["id"]
}

RawKeyboards() {
    result := Map()
    size := A_PtrSize * 2, count := 0
    if DllCall("GetRawInputDeviceList", "Ptr", 0, "UInt*", &count, "UInt", size, "UInt") = 0xFFFFFFFF || !count
        return result
    buf := Buffer(count * size)
    n := DllCall("GetRawInputDeviceList", "Ptr", buf, "UInt*", &count, "UInt", size, "UInt")
    if n = 0xFFFFFFFF
        return result
    Loop n {
        offset := (A_Index - 1) * size
        handle := NumGet(buf, offset, "Ptr")
        type := NumGet(buf, offset + A_PtrSize, "UInt")
        if type != 1 || !handle
            continue
        chars := 0
        DllCall("GetRawInputDeviceInfoW", "Ptr", handle, "UInt", 0x20000007, "Ptr", 0, "UInt*", &chars, "UInt")
        if !chars
            continue
        name := Buffer((chars + 1) * 2, 0)
        ret := DllCall("GetRawInputDeviceInfoW", "Ptr", handle, "UInt", 0x20000007, "Ptr", name, "UInt*", &chars, "UInt")
        if ret != 0xFFFFFFFF
            result[handle] := StrGet(name, "UTF-16")
    }
    return result
}
DeviceName(path) {
    if RegExMatch(path, "i)00001124-0000-1000-8000-00805f9b34fb.*PID[&_]?8918") {
        col := RegExMatch(path, "i)Col(\d+)", &m) ? " · HID " m[1] : ""
        return "BT3.0 Keyboard" col
    }
    parts := StrSplit(path, "#")
    if parts.Length >= 3 {
        bus := SubStr(parts[1], 5)
        reg := "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Enum\" bus "\" parts[2] "\" parts[3]
        try {
            name := RegRead(reg, "FriendlyName")
            if name != ""
                return name
        }
        return SubStr(parts[2], 1, 36)
    }
    return SubStr(path, 1, 36)
}
RegisterRaw() {
    global app
    rid := Buffer(8 + A_PtrSize, 0)
    NumPut("UShort", 1, rid, 0), NumPut("UShort", 6, rid, 2)
    NumPut("UInt", 0x100, rid, 4), NumPut("Ptr", app["gui"].Hwnd, rid, 8)
    if DllCall("RegisterRawInputDevices", "Ptr", rid, "UInt", 1, "UInt", rid.Size)
        OnMessage(0xFF, RawMessage)
    OnMessage(0x219, DeviceNotification)
}
DeviceNotification(wParam, lParam, msg, hwnd) {
    global app
    if app["mode"] != "off" {
        StopMode()
        SetNotice("장치 변경으로 중지했습니다. 연결 목록에서 장치를 다시 확인하세요.")
    }
}
RawMessage(wParam, lParam, msg, hwnd) {
    global app
    if app["mode"] != "capture" || !app["rawCaptureHandle"]
        return
    header := 8 + 2 * A_PtrSize, bytes := 0
    DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", 0, "UInt*", &bytes, "UInt", header)
    if bytes < header + 16
        return
    data := Buffer(bytes)
    if DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", data, "UInt*", &bytes, "UInt", header, "UInt") = 0xFFFFFFFF
        return
    if NumGet(data, 0, "UInt") != 1 || NumGet(data, 8, "Ptr") != app["rawCaptureHandle"]
        return
    code := NumGet(data, header, "UShort"), flags := NumGet(data, header + 2, "UShort")
    if code = 0 || code = 0xFF
        return
    if flags & 2
        code |= 0x100
    CaptureEvent(code, !(flags & 1))
}
CurrentIds() {
    global app
    result := Map(), duplicates := Map()
    if !app["ahi"]
        return result
    for id, dev in app["ahi"].GetDeviceList() {
        if dev.IsMouse || id > 10 || dev.Handle = ""
            continue
        key := "A:" dev.Handle
        if result.Has(key)
            duplicates[key] := true
        else
            result[key] := id
    }
    for key in duplicates
        result.Delete(key)
    return result
}
CheckDevice(*) {
    global app
    if app["mode"] != "active"
        return
    try {
        ids := CurrentIds()
        for id, session in app["sessions"]
            if !ids.Has(session["key"]) || ids[session["key"]] != id {
                StopMode()
                SetNotice("장치 ID가 변경되어 매핑을 중지했습니다. 다시 연결하세요.")
                return
            }
    } catch {
        StopMode()
        SetNotice("장치 상태 확인 실패로 매핑을 중지했습니다.")
    }
}
ToggleMapping(*) {
    global app
    if app["mode"] = "active" || app["mode"] = "global" {
        StopMode()
        return
    }
    StopMode()
    try {
        ids := CurrentIds()
        rawCount := 0, ahiCount := 0, hasCaps := false
        for key, dev in app["devices"] {
            if dev["kind"] = "R" {
                rawCount += 1
                if dev["rules"].Has("3A") && dev["rules"]["3A"] = "HANGUL"
                    hasCaps := true
            } else
                ahiCount += 1
        }
        if app["selected"] != "" && rawCount && app["devices"].Count > 1 && !ahiCount {
            SetNotice("여러 장치의 서로 다른 규칙은 Interception이 필요합니다. 전역 적용은 가상 키보드를 선택하세요.")
            return
        }
        if app["selected"] = "" || (rawCount && !ahiCount) || !app["devices"].Count {
            if !app["globalCapsAllowed"] {
                if MsgBox("전역 매핑은 모든 키보드에 적용됩니다. 지금 허용할까요?", "전역 매핑 허용", "YesNo Icon!") != "Yes" {
                    SetNotice("전역 매핑을 시작하지 않았습니다.")
                    return
                }
                app["globalCapsAllowed"] := true
                IniWrite("1", HarborData "\Settings.ini", "IME", "GlobalCaps")
            }
            if rawCount && app["selected"] != "" {
                connected := Map()
                for handle, path in RawKeyboards()
                    connected[path] := true
                for key, dev in app["devices"]
                    if !connected.Has(dev["handle"]) {
                        SetNotice("저장된 감지 장치가 연결되지 않았습니다.")
                        return
                    }
            }
            StartGlobalMapping()
            return
        }
        for key, dev in app["devices"] {
            if dev["kind"] != "A" || !ids.Has(key) {
                SetNotice("모든 장치에 Interception 연결이 필요합니다. 감지 전용 장치는 연결 변경으로 교체하세요.")
                return
            }
        }
        app["mode"] := "active"
        for key, dev in app["devices"] {
            id := ids[key]
            app["sessions"][id] := Map("key",key,"physical",Map(),"routes",Map())
            needed := Map()
            for source, action in dev["rules"]
                for part in StrSplit(source, "+")
                    needed[part] := true
            if app["layerTrigger"] != "" {
                needed[app["layerTrigger"]] := true
                for source, action in app["layer"]
                    needed[source] := true
            }
            for part in needed {
                code := Integer("0x" part)
                app["ahi"].SubscribeKey(id, code, true, ActiveEvent.Bind(id, code))
                app["subscriptions"].Push([id,code])
            }
        }
        app["stateText"].Text := "●  매핑 활성 · " app["sessions"].Count "개 장치"
        app["toggle"].Text := "매핑 일시 중지"
        SetNotice("프로필의 모든 장치에 규칙을 적용합니다. 문제가 생기면 일시 중지 또는 Ctrl+Alt+F12를 사용하세요.")
    } catch as e {
        StopMode()
        SetNotice("매핑 시작 실패 · " e.Message)
    }
}
ToggleCapture(*) {
    global app
    if app["mode"] = "capture" {
        StopMode()
        return
    }
    StartCapture(false)
}
StartCapture(editor) {
    global app
    StopMode()
    if !RequireSelected()
        return false
    dev := app["devices"][app["selected"]]
    app["editorCapture"] := editor
    if dev["kind"] = "R" {
        raw := RawKeyboards()
        for handle, path in raw
            if path = dev["handle"] {
                app["rawCaptureHandle"] := handle
                app["mode"] := "capture"
                app["stateText"].Text := "●  Raw Input 감지 중"
                SetNotice("선택한 키보드에서 키를 누르세요.")
                return true
            }
        SetNotice("감지 장치가 연결되어 있지 않습니다.")
        return false
    }
    try {
        ids := CurrentIds()
        if !ids.Has(app["selected"]) {
            SetNotice("장치를 찾지 못했습니다. 연결을 다시 확인하세요.")
            return false
        }
        id := ids[app["selected"]]
        app["captureId"] := id
        app["ahi"].SubscribeKeyboard(id, false, CaptureEvent)
        app["mode"] := "capture"
        app["stateText"].Text := "●  키 감지 중 · 매핑 중지"
        SetNotice("선택한 키보드에서 키를 누르세요. Fn 단독은 신호가 없을 수 있습니다.")
        return true
    } catch as e {
        StopMode()
        SetNotice("키 감지 실패 · " e.Message)
        return false
    }
}
CaptureEvent(code, state) {
    global app
    if app["mode"] != "capture"
        return
    key := Hex(code), down := app["capture"]
    if state {
        if down.Has(key)
            return
        combination := Chord(key, down)
        down[key] := true
        if app.Has("keyControls") && app["keyControls"].Has(key) {
            app["visualSelected"] := key
            PulseVisual(key)
        }
        SetNotice("물리 감지 · " KeyLabel(combination) "  [SC " combination "]")
        if app["editorCapture"] && (!app.Has("capturePeak") || down.Count >= app["capturePeak"]) {
            app["capturedCode"] := combination
            app["capturePeak"] := down.Count
        }
    } else {
        if down.Has(key)
            down.Delete(key)
        if app["editorCapture"] && !down.Count && app.Has("capturedCode")
            SetTimer(FinishCapture, -10)
    }
}
FinishCapture() {
    global app
    if app["mode"] != "capture" || !app["editorCapture"]
        return
    code := app["capturedCode"]
    StopMode()
    app["editorResult"].Call(code)
}
ActiveEvent(id, code, state) {
    global app
    if app["mode"] != "active" || !app["sessions"].Has(id)
        return
    session := app["sessions"][id]
    key := Hex(code), down := session["physical"], routes := session["routes"]
    if app["layerTrigger"] != "" && key = app["layerTrigger"] {
        session["layerDown"] := !!state
        held := false
        for sessionId, current in app["sessions"]
            if current.Has("layerDown") && current["layerDown"]
                held := true
        ShowHeldLayer(held)
        return
    }
    rules := app["devices"][session["key"]]["rules"]
    if state {
        if down.Has(key) {
            if routes.Has(key) {
                dst := routes[key]
                if IsKeyAction(dst) && !IsMod(LastActionKey(dst))
                    SendScan(id, LastActionKey(dst), 1)
            }
            return
        }
        combination := Chord(key, down)
        if session.Has("layerDown") && session["layerDown"] && app["layer"].Has(key)
            dst := app["layer"][key]
        else if InStr(combination, "+") && rules.Has(combination) {
            for mod in StrSplit(combination, "+") {
                if mod != key && routes.Has(mod) {
                    ReleaseAction(routes[mod], false, id)
                    routes.Delete(mod)
                }
            }
            dst := rules[combination]
        } else
            dst := rules.Has(key) ? rules[key] : key
        down[key] := true, routes[key] := dst
        PressAction(id, dst)
    } else {
        if routes.Has(key) {
            ReleaseAction(routes[key], true, id)
            routes.Delete(key)
        }
        if down.Has(key)
            down.Delete(key)
    }
}
IsKeyAction(dst) => dst != "HANGUL" && dst != "START" && dst != "BLOCK"
SendScan(id, dst, state) {
    global app
    try app["ahi"].SendKeyEvent(id, Integer("0x" dst), state)
}
PressAction(id, dst) {
    global app
    if InStr(dst, "+") {
        for part in StrSplit(dst, "+")
            PressAction(id, part)
        return
    }
    if dst = "HANGUL" {
        SendHangul()
        return
    }
    if dst = "START" || dst = "BLOCK"
        return
    counts := app["counts"]
    if counts.Has(dst)
        counts[dst]["n"] += 1
    else {
        counts[dst] := Map("n",1,"id",id)
        SendScan(id, dst, 1)
    }
}
ReleaseAction(dst, allowStart, id := 0) {
    global app
    if InStr(dst, "+") {
        parts := StrSplit(dst, "+")
        Loop parts.Length
            ReleaseAction(parts[parts.Length - A_Index + 1], allowStart, id)
        return
    }
    if dst = "START" {
        if allowStart && id {
            SendScan(id, "15B", 1)
            SendScan(id, "15B", 0)
        }
        return
    }
    if dst = "HANGUL" || dst = "BLOCK"
        return
    counts := app["counts"]
    if !counts.Has(dst)
        return
    entry := counts[dst]
    if entry["n"] <= 1 {
        counts.Delete(dst)
        SendScan(entry["id"], dst, 0)
    } else
        entry["n"] -= 1
}
StopMode() {
    global app
    StopVisualCapture()
    mode := app["mode"]
    if mode = "global"
        StopGlobalMapping()
    if app.Has("previousView")
        ShowHeldLayer(false)
    app["mode"] := "off"
    app["globalCapsDown"] := false
    if mode = "active" {
        for sub in app["subscriptions"]
            try app["ahi"].UnsubscribeKey(sub[1], sub[2])
        app["subscriptions"] := []
        ; Avoid sending to a potentially reassigned Interception ID.
        ids := Map()
        try ids := CurrentIds()
        for dst, entry in app["counts"] {
            id := entry["id"]
            if app["sessions"].Has(id) {
                key := app["sessions"][id]["key"]
                if ids.Has(key) && ids[key] = id
                    SendScan(id, dst, 0)
            }
        }
    } else if mode = "capture" && app["captureId"]
        try app["ahi"].UnsubscribeKeyboard(app["captureId"])
    app["captureId"] := 0, app["rawCaptureHandle"] := 0
    app["counts"].Clear(), app["sessions"].Clear()
    app["capture"].Clear(), app["editorCapture"] := false
    if app.Has("capturePeak")
        app.Delete("capturePeak")
    if app.Has("capturedCode")
        app.Delete("capturedCode")
    if app.Has("stateText") {
        app["stateText"].Text := "●  매핑 일시 중지"
        app["toggle"].Text := "매핑 시작"
    }
}
Shutdown(*) {
    global app
    StopWheelHook()
    StopMode()
    if app["dirty"] && !(A_Args.Length && InStr(A_Args[1], "-test")) {
        if MsgBox("저장하지 않은 변경 사항이 있습니다. 저장할까요?", "종료", "YesNo") = "Yes"
            SaveProfile()
    }
}
UpdateExitRequest(wParam, lParam, msg, hwnd) {
    global app
    if hwnd = app["gui"].Hwnd && wParam = DllCall("GetCurrentProcessId", "UInt")
        ExitHarbor()
}
AssertTest(condition, message) {
    if !condition
        throw Error(message)
}
IntegrationTest() {
    global app, profileDir
    oldDir := profileDir
    failed := false
    profileDir := HarborData "\_test_" NewId()
    DirCreate(profileDir)
    try {
        one := Map("name","내장","kind","A","handle","test-one","rules",Map("3A","1D"))
        two := Map("name","외장","kind","A","handle","test-two","rules",Map("38","1D","39","START"))
        devices := Map("A:test-one",one,"A:test-two",two)
        app["profiles"]["test"] := Map("name","테스트","user","사용자","devices",devices,"template",DefaultRules(),"trigger","11D","layer",Map("1E","3B"))
        WriteProfile("test")
        path := profileDir "\test.ini"
        AssertTest(IniRead(path,"Profile","DeviceCount") = 2, "장치 수 저장")
        AssertTest(IniRead(path,"Device2","Name") = "외장", "유니코드 저장")
        AssertTest(ReadRules(path,"Device2Rules")["39"] = "START", "장치별 규칙 저장")
        LoadProfiles()
        AssertTest(app["profiles"]["test"]["trigger"] = "11D" && app["profiles"]["test"]["layer"]["1E"] = "3B", "레이어 저장 및 불러오기")
        AssertTest(app["profiles"]["test"]["devices"]["A:test-two"]["rules"]["39"] = "START", "프로필 다시 읽기")
        copy := CloneDevices(devices)
        copy["A:test-one"]["rules"]["3A"] := "38"
        AssertTest(one["rules"]["3A"] = "1D", "프로필 규칙 복제 분리")
        app["devices"] := devices
        fake := TestInterception()
        app["ahi"] := fake
        app["sessions"] := Map(1,Map("key","A:test-one","physical",Map(),"routes",Map()),2,Map("key","A:test-two","physical",Map(),"routes",Map()))
        app["mode"] := "active"
        ActiveEvent(1,0x3A,1)
        ActiveEvent(2,0x38,1)
        AssertTest(fake.events.Length = 1 && fake.events[1][2] = 0x1D, "동일 출력 중복 누름 방지")
        ActiveEvent(1,0x3A,0)
        AssertTest(fake.events.Length = 1, "다른 장치가 누른 키 유지")
        ActiveEvent(2,0x38,0)
        AssertTest(fake.events.Length = 2 && fake.events[2][3] = 0, "마지막 해제")
        ActiveEvent(2,0x39,1)
        ActiveEvent(2,0x39,0)
        AssertTest(fake.events.Length = 4 && fake.events[3][2] = 0x15B, "시작 메뉴 동작")
        one["rules"]["1D+38+39"] := "START"
        ActiveEvent(1,0x1D,1)
        ActiveEvent(1,0x38,1)
        ActiveEvent(1,0x39,1)
        ActiveEvent(1,0x39,0)
        ActiveEvent(1,0x38,0)
        ActiveEvent(1,0x1D,0)
        AssertTest(app["counts"].Count = 0 && fake.events[fake.events.Length][2] = 0x15B, "조합 키 해제")
        one["rules"]["1E"] := "11D+30"
        n := fake.events.Length
        ActiveEvent(1, 0x1E, 1)
        ActiveEvent(1, 0x1E, 0)
        AssertTest(fake.events.Length = n+4 && fake.events[n+1][2] = 0x11D
            && fake.events[n+2][2] = 0x30 && fake.events[n+3][3] = 0
            && fake.events[n+4][2] = 0x11D && fake.events[n+4][3] = 0, "확장 수정키 조합 해제")
        ActiveEvent(1,0x3A,1)
        fake.handles[1] := "reassigned"
        before := fake.events.Length
        StopMode()
        AssertTest(fake.events.Length = before && app["mode"] = "off", "재할당 ID로 해제 전송 방지")
        FileAppend("Integration tests passed" Chr(10), "*")
    } catch as e {
        FileAppend("Integration test failed: " e.Message " at " e.Line Chr(10), "*")
        failed := true
    } finally {
        app["ahi"] := 0
        if FileExist(profileDir "\test.ini")
            FileDelete(profileDir "\test.ini")
        DirDelete(profileDir)
        profileDir := oldDir
    }
    if failed
        ExitApp(1)
}
SelfTest() {
    global app
    failures := 0
    tests := [
        VisualCaptureTest(),
        ValidAction("11D+30"),
        LastActionKey("11D+30") = "30",
        ValidSource("3A"),
        ValidSource("38+15B"),
        !ValidSource("bad!"),
        ValidAction("HANGUL"),
        ValidAction("START"),
        !ValidAction("unknown"),
        DefaultRules()["3A"] = "138",
        DefaultRules()["38"] = "1D",
        Chord("15B", Map("38",true)) = "38+15B",
        KeyLabel("148") = "위",
        !DefaultRules().Has("148"),
        ValidSource("148"),
        ValidSource("38+14B"),
        DefaultRules()["1D+38+39"] = "START",
        Chord("38", Map("64",true)) = "64+38",
        CloneDevices(Map("A:test",Map("rules",Map("3A","HANGUL"))))["A:test"]["rules"]["3A"] = "HANGUL"
    ]
    for ok in tests
        if !ok
            failures += 1
    FileAppend("Self-test: " tests.Length - failures "/" tests.Length " passed`n", "*")
    if failures
        ExitApp(1)
}
; Start the saved global Caps setting when the application opens.
StartAutomaticCaps() {
    global app
    if !app["globalCapsAllowed"] || app["mode"] != "off"
        return
    if app["devices"].Count
        return
    for key, dev in app["devices"]
        if dev["kind"] = "A"
            return
    if app["devices"].Count {
        connected := Map()
        for handle, path in RawKeyboards()
            connected[path] := true
        for key, dev in app["devices"]
            if !connected.Has(dev["handle"])
                return
    }
    StartGlobalMapping()
}

; Global fallback uses the Windows keyboard hook. It cannot identify the source keyboard.
GlobalCapsEnabled() {
    global app
    return app["mode"] = "global"
}
GlobalCapsDown() {
    global app
    if !app["globalCapsDown"] {
        app["globalCapsDown"] := true
        SendHangul()
    }
}
GlobalCapsUp() {
    global app
    app["globalCapsDown"] := false
}
SendHangul() {
    global app
    if ToggleFocusedIme()
        return
    switch app["imeMethod"] {
        case "RALT": SendInput("{RAlt}")
        case "SHIFTSPACE": SendInput("+{Space}")
        default: SendInput("{vk15}")
    }
}
ImeSettings(*) {
    global app
    StopMode()
    d := Gui("+Owner" app["gui"].Hwnd " -MaximizeBox", "한/영 전환 설정")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y18 w440 h38", "Windows의 한국어 키보드 종류에 맞는 전환 키를 선택하세요.")
    methods := ["VK15","RALT","SHIFTSPACE"]
    labels := ["한/영 키 (VK 15)","오른쪽 Alt","Shift + Space"]
    idx := 1
    for i, method in methods
        if method = app["imeMethod"]
            idx := i
    choice := d.AddDropDownList("x20 y58 w440 Choose" idx, labels)
    allow := d.AddCheckbox("x20 y105 w440 h26", "감지 전용 프로필에서 전역 Caps Lock 허용")
    allow.Value := app["globalCapsAllowed"] ? 1 : 0
    d.AddText("x20 y138 w440 h60", "전역 모드는 모든 키보드의 Caps Lock을 한/영으로 바꿉니다. 감지 전용 장치의 다른 규칙은 적용하지 않습니다.")
    d.AddButton("x20 y205 w130 h32", "저장").OnEvent("Click", Save)
    d.AddButton("x165 y205 w130 h32", "취소").OnEvent("Click", (*) => d.Destroy())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w480 h255")
    Save(*) {
        app["imeMethod"] := methods[choice.Value]
        app["globalCapsAllowed"] := !!allow.Value
        IniWrite(app["imeMethod"], HarborData "\Settings.ini", "IME", "Method")
        IniWrite(allow.Value, HarborData "\Settings.ini", "IME", "GlobalCaps")
        d.Destroy()
        SetNotice("한/영 설정을 저장했습니다. 매핑 시작을 누르세요.")
    }
}
; Global emergency exit remains available through the normal keyboard hook.
^!F12::ExitApp()

VisualCaptureTest() {
    c := Map("source","1E","down",Map(),"result","","cancel",false)
    VisualCaptureStep(c, "1D", true)
    VisualCaptureStep(c, "11D", true)
    ok := c["result"] = "1D+11D"
    VisualCaptureStep(c, "1D", false)
    VisualCaptureStep(c, "11D", false)
    c := Map("source","1E","down",Map(),"result","","cancel",false)
    VisualCaptureStep(c, "30", true)
    VisualCaptureStep(c, "30", true)
    VisualCaptureStep(c, "30", false)
    ok := ok && c["result"] = "30" && !c["down"].Count
    c := Map("source","1E","down",Map(),"result","","cancel",false)
    VisualCaptureStep(c, "01", true)
    VisualCaptureStep(c, "01", false)
    return ok && c["cancel"] && !c["down"].Count
}
