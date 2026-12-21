global HarborVersion := "0.3.1"
global HarborStore := FileExist(A_ScriptDir "\StoreMode.flag") != ""

UpdateSettings(*) {
    global HarborStore, HarborData
    if HarborStore {
        if MsgBox("Microsoft Store의 라이브러리에서 앱 업데이트를 확인하세요. 지금 열까요?", "Key Harbor 업데이트", "YesNo") = "Yes"
            Run("ms-windows-store://downloadsandupdates")
        return
    }
    StopMode()
    file := HarborData "\Settings.ini"
    config := A_ScriptDir "\UpdateConfig.ini"
    repo := IniRead(config, "Release", "Repo", "")
    pin := IniRead(config, "Release", "SignerThumbprint", "")
    enabled := IniRead(file, "Update", "Automatic", "1") = "1"
    d := Gui("+Owner" appGuiHwnd() " -MaximizeBox", "Key Harbor 업데이트")
    d.SetFont("s10", "Segoe UI")
    d.AddText("x20 y18 w440 h55", repo != "" && pin != "" ? "서명된 릴리스를 주기적으로 확인합니다." : "배포 저장소와 서명 인증서가 구성되면 업데이트를 사용할 수 있습니다.")
    check := d.AddCheckbox("x20 y80 w440 h28", "시작 시 및 6시간마다 업데이트 확인")
    check.Value := enabled
    d.AddButton("x20 y125 w130 h32", "저장").OnEvent("Click", Save)
    d.AddButton("x165 y125 w130 h32", "지금 확인").OnEvent("Click", (*) => CheckUpdates(true))
    d.AddButton("x310 y125 w130 h32", "닫기").OnEvent("Click", (*) => d.Destroy())
    d.OnEvent("Close", (*) => d.Destroy())
    d.Show("w465 h180")
    Save(*) {
        IniWrite(check.Value, file, "Update", "Automatic")
        d.Destroy()
    }
}
appGuiHwnd() {
    global app
    return app["gui"].Hwnd
}
CheckUpdates(manual := false) {
    global HarborStore, HarborVersion, HarborData, app
    if HarborStore {
        if manual
            Run("ms-windows-store://downloadsandupdates")
        return
    }
    if !manual && IniRead(HarborData "\Settings.ini", "Update", "Automatic", "1") != "1"
        return
    config := A_ScriptDir "\UpdateConfig.ini"
    repo := IniRead(config, "Release", "Repo", "")
    pin := IniRead(config, "Release", "SignerThumbprint", "")
    if !RegExMatch(repo, "^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$") || !RegExMatch(pin, "i)^[0-9a-f]{40}$") {
        if manual
            MsgBox("배포 저장소와 서명 인증서가 아직 구성되지 않았습니다.", "Key Harbor 업데이트")
        return
    }
    ps := A_WinDir "\System32\WindowsPowerShell\v1.0\powershell.exe"
    cmd := '"' ps '" -NoProfile -File "' A_ScriptDir '\Update.ps1" -Repo "' repo '" -Version "' HarborVersion '" -Pin "' pin '" -AppPid ' DllCall("GetCurrentProcessId", "UInt") ' -Hwnd ' app["gui"].Hwnd
    if !manual
        cmd .= " -Quiet"
    try Run(cmd, A_ScriptDir, "Hide")
    catch as e {
        if manual
            MsgBox(e.Message, "Key Harbor 업데이트")
    }
}
StartUpdateChecks() {
    global HarborStore
    if HarborStore
        return
    SetTimer(AutoUpdateCheck, -5000)
    SetTimer(AutoUpdateCheck, 21600000)
}
AutoUpdateCheck() => CheckUpdates(false)
