global HarborVersion := "0.3.4"
global HarborStore := FileExist(A_ScriptDir "\StoreMode.flag") != ""

UpdateSettings(*) {
    global HarborStore
    if HarborStore {
        if MsgBox("Microsoft Store에서 업데이트를 확인할까요?", "Key Harbor", "YesNo") = "Yes"
            Run("ms-windows-store://downloadsandupdates")
        return
    }
    d := Gui("+Owner" appGuiHwnd() " -MaximizeBox", "업데이트")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y20 w420 h45", "Key Harbor는 실행할 때마다 새 릴리스를 확인합니다.")
    d.AddButton("x20 y78 w130 h32", "지금 확인").OnEvent("Click", (*) => CheckUpdates(true))
    d.AddButton("x300 y78 w130 h32", "닫기").OnEvent("Click", (*) => d.Destroy())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w450 h130")
}
appGuiHwnd() {
    global app
    return app["gui"].Hwnd
}
StartUpdateChecks() {
    global HarborStore
    if !HarborStore {
        OnExit(CleanupUpdateCheck)
        SetTimer(AutoUpdateCheck, -1000)
    }
}
AutoUpdateCheck() => CheckUpdates(false)
CheckUpdates(manual := false) {
    global HarborStore, HarborVersion, app
    if HarborStore {
        if manual
            Run("ms-windows-store://downloadsandupdates")
        return
    }
    if app.Has("updateCheck") {
        if manual
            app["updateCheck"]["manual"] := true
        return
    }
    config := A_ScriptDir "\UpdateConfig.ini"
    repo := IniRead(config, "Release", "Repo", "")
    if !RegExMatch(repo, "^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$") {
        if manual
            MsgBox("업데이트 저장소가 구성되지 않았습니다.", "Key Harbor")
        return
    }
    result := A_Temp "\KeyHarborCheck-" DllCall("GetCurrentProcessId", "UInt") "-" A_TickCount ".txt"
    ps := A_WinDir "\System32\WindowsPowerShell\v1.0\powershell.exe"
    cmd := '"' ps '" -NoProfile -NonInteractive -File "' A_ScriptDir '\CheckUpdate.ps1" -Repo "' repo '" -Version "' HarborVersion '" -Result "' result '"'
    try {
        Run(cmd, A_ScriptDir, "Hide", &pid)
        app["updateCheck"] := Map("path",result,"pid",pid,"manual",manual)
        SetTimer(PollUpdateCheck, 300)
    } catch as e {
        if manual
            MsgBox(e.Message, "Key Harbor 업데이트")
    }
}
PollUpdateCheck() {
    global app
    if !app.Has("updateCheck")
        return
    check := app["updateCheck"]
    if ProcessExist(check["pid"])
        return
    SetTimer(PollUpdateCheck, 0)
    app.Delete("updateCheck")
    result := ""
    try result := Trim(FileRead(check["path"], "UTF-8"))
    try FileDelete(check["path"])
    try FileDelete(check["path"] ".tmp")
    if RegExMatch(result, "^new\|(\d+\.\d+\.\d+)$", &match) {
        app["availableVersion"] := match[1]
        app["updateButton"].Text := "업데이트 가능 · " match[1]
        app["updateButton"].Visible := true
        if check["manual"]
            MsgBox("새 버전 " match[1] "을 사용할 수 있습니다.", "Key Harbor 업데이트")
    } else {
        app["updateButton"].Visible := false
        if app.Has("availableVersion")
            app.Delete("availableVersion")
        if check["manual"]
            MsgBox(result = "current" ? "최신 버전입니다." : "릴리스 확인을 완료하지 못했습니다. 연결 상태와 릴리스를 확인하세요.", "Key Harbor 업데이트")
    }
}
InstallAvailableUpdate(*) {
    global app, HarborVersion
    if !app.Has("availableVersion")
        return
    config := A_ScriptDir "\UpdateConfig.ini"
    repo := IniRead(config, "Release", "Repo", "")
    pin := IniRead(config, "Release", "SignerThumbprint", "")
    if !RegExMatch(repo, "^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$") || !RegExMatch(pin, "i)^[0-9a-f]{40}$") {
        if MsgBox("이 빌드에는 설치 서명 인증서가 구성되지 않았습니다. GitHub 릴리스 페이지를 열까요?", "Key Harbor 업데이트", "YesNo") = "Yes" && RegExMatch(repo, "^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
            Run("https://github.com/" repo "/releases")
        return
    }
    ps := A_WinDir "\System32\WindowsPowerShell\v1.0\powershell.exe"
    cmd := '"' ps '" -NoProfile -File "' A_ScriptDir '\Update.ps1" -Repo "' repo '" -Version "' HarborVersion '" -Pin "' pin '" -AppPid ' DllCall("GetCurrentProcessId", "UInt") ' -Hwnd ' app["gui"].Hwnd
    try Run(cmd, A_ScriptDir, "Hide")
    catch as e
        MsgBox(e.Message, "Key Harbor 업데이트")
}
CleanupUpdateCheck(*) {
    global app
    if !app.Has("updateCheck")
        return
    check := app["updateCheck"]
    SetTimer(PollUpdateCheck, 0)
    if ProcessExist(check["pid"])
        try ProcessClose(check["pid"])
    try FileDelete(check["path"])
    try FileDelete(check["path"] ".tmp")
}
