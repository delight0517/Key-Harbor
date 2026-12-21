; Owner-drawn native buttons keep text and interaction independent of static-control repainting.
StudioControl(g, options, label, bg, fg, panel, callback) {
    global studioStyles
    ctrl := g.AddButton(options, label)
    studioStyles[ctrl.Hwnd] := Map("bg",bg,"fg",fg,"panel",panel)
    ctrl.OnEvent("Click", callback)
    ; AHK creates push buttons with a default type. Set BS_OWNERDRAW after creation.
    style := DllCall("GetWindowLongW", "Ptr", ctrl.Hwnd, "Int", -16, "UInt")
    DllCall("SetWindowLongW", "Ptr", ctrl.Hwnd, "Int", -16, "Int", (style & ~0xF) | 0xB)
    DllCall("SetWindowPos", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x37)
    DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", true)
    return ctrl
}
StudioColor(ctrl, bg, fg) {
    global studioStyles
    style := studioStyles[ctrl.Hwnd]
    style["bg"] := bg, style["fg"] := fg
    DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", false)
}
StudioRGB(hex) {
    return Integer("0x" SubStr(hex, 1, 2)) | (Integer("0x" SubStr(hex, 3, 2)) << 8) | (Integer("0x" SubStr(hex, 5, 2)) << 16)
}
StudioShade(hex, amount) {
    r := Min(255, Max(0, Integer("0x" SubStr(hex,1,2)) + amount))
    g := Min(255, Max(0, Integer("0x" SubStr(hex,3,2)) + amount))
    b := Min(255, Max(0, Integer("0x" SubStr(hex,5,2)) + amount))
    return Format("{:02X}{:02X}{:02X}", r, g, b)
}
DrawStudioControl(wParam, item, msg, parent) {
    global studioStyles, studioHover
    if NumGet(item, 0, "UInt") != 4
        return
    hwnd := NumGet(item, A_PtrSize = 8 ? 24 : 20, "Ptr")
    if !studioStyles.Has(hwnd)
        return
    dc := NumGet(item, A_PtrSize = 8 ? 32 : 24, "Ptr")
    rect := item + (A_PtrSize = 8 ? 40 : 28)
    style := studioStyles[hwnd], state := NumGet(item, 16, "UInt")
    bg := StudioShade(style["bg"], (state & 1) ? -22 : hwnd = studioHover ? 10 : 0)
    panel := DllCall("CreateSolidBrush", "UInt", StudioRGB(style["panel"]), "Ptr")
    DllCall("FillRect", "Ptr", dc, "Ptr", rect, "Ptr", panel)
    DllCall("DeleteObject", "Ptr", panel)
    brush := DllCall("CreateSolidBrush", "UInt", StudioRGB(bg), "Ptr")
    pen := DllCall("CreatePen", "Int", 0, "Int", 1, "UInt", StudioRGB(StudioShade(bg, -12)), "Ptr")
    oldBrush := DllCall("SelectObject", "Ptr", dc, "Ptr", brush, "Ptr")
    oldPen := DllCall("SelectObject", "Ptr", dc, "Ptr", pen, "Ptr")
    DllCall("RoundRect", "Ptr", dc, "Int", NumGet(rect,0,"Int"), "Int", NumGet(rect,4,"Int"), "Int", NumGet(rect,8,"Int"), "Int", NumGet(rect,12,"Int"), "Int", 8, "Int", 8)
    DllCall("SelectObject", "Ptr", dc, "Ptr", oldBrush)
    DllCall("SelectObject", "Ptr", dc, "Ptr", oldPen)
    DllCall("DeleteObject", "Ptr", brush), DllCall("DeleteObject", "Ptr", pen)
    font := DllCall("SendMessage", "Ptr", hwnd, "UInt", 0x31, "Ptr", 0, "Ptr", 0, "Ptr")
    oldFont := font ? DllCall("SelectObject", "Ptr", dc, "Ptr", font, "Ptr") : 0
    DllCall("SetBkMode", "Ptr", dc, "Int", 1)
    DllCall("SetTextColor", "Ptr", dc, "UInt", StudioRGB(style["fg"]))
    length := DllCall("GetWindowTextLengthW", "Ptr", hwnd, "Int")
    label := Buffer((length+1)*2, 0)
    DllCall("GetWindowTextW", "Ptr", hwnd, "Ptr", label, "Int", length+1)
    if style.Has("physical") && style["physical"] != "" {
        mainRect := Buffer(16), subRect := Buffer(16)
        DllCall("RtlMoveMemory", "Ptr", mainRect, "Ptr", rect, "UPtr", 16)
        DllCall("RtlMoveMemory", "Ptr", subRect, "Ptr", rect, "UPtr", 16)
        height := NumGet(rect, 12, "Int") - NumGet(rect, 4, "Int")
        NumPut("Int", NumGet(rect,4,"Int") + 1, mainRect, 4)
        NumPut("Int", NumGet(rect,4,"Int") + Round(height * 0.57), mainRect, 12)
        NumPut("Int", NumGet(rect,4,"Int") + Round(height * 0.57), subRect, 4)
        DllCall("DrawTextW", "Ptr", dc, "Ptr", label, "Int", length, "Ptr", mainRect, "UInt", 0x829)
        smallFont := DllCall("CreateFontW", "Int", -11, "Int", 0, "Int", 0, "Int", 0, "Int", 400, "UInt", 0, "UInt", 0, "UInt", 0, "UInt", 1, "UInt", 0, "UInt", 0, "UInt", 0, "UInt", 0, "Str", "Segoe UI", "Ptr")
        previousFont := smallFont ? DllCall("SelectObject", "Ptr", dc, "Ptr", smallFont, "Ptr") : 0
        DllCall("SetTextColor", "Ptr", dc, "UInt", StudioRGB("526783"))
        physical := style["physical"]
        DllCall("DrawTextW", "Ptr", dc, "Str", physical, "Int", -1, "Ptr", subRect, "UInt", 0x829)
        if previousFont
            DllCall("SelectObject", "Ptr", dc, "Ptr", previousFont)
        if smallFont
            DllCall("DeleteObject", "Ptr", smallFont)
    } else
        DllCall("DrawTextW", "Ptr", dc, "Ptr", label, "Int", length, "Ptr", rect, "UInt", 0x825)
    if oldFont
        DllCall("SelectObject", "Ptr", dc, "Ptr", oldFont)
    return 1
}
PaletteClick(code, *) {
    global app
    ApplyVisualAction(app["visualSelected"], code)
}
StartStudioInteraction() {
    global app
    Thread("Interrupt", 0)
    InstallMouseHook()
    ghost := Gui("-Caption +ToolWindow +AlwaysOnTop +E0x20 +E0x08000000 -DPIScale")
    ghost.BackColor := "146D62"
    ghost.SetFont("s10 Bold cFFFFFF", "Segoe UI")
    app["dragGhostText"] := ghost.AddText("x0 y0 w120 h36 +Center +0x200 Background146D62", "")
    ghost.Show("Hide w120 h36")
    app["dragGhost"] := ghost
    OnMessage(0x84, StudioGhostHitTest)
    ; Subclass each source button so even very fast drags deliver their release.
    app["studioSubclass"] := CallbackCreate(StudioSubclass, , 6)
    for code, ctrl in app["keyControls"]
        DllCall("comctl32\SetWindowSubclass", "Ptr", ctrl.Hwnd, "Ptr", app["studioSubclass"], "UPtr", 1, "UPtr", 0)
    for hwnd, value in app["dragActions"]
        DllCall("comctl32\SetWindowSubclass", "Ptr", hwnd, "Ptr", app["studioSubclass"], "UPtr", 1, "UPtr", 0)
    SetTimer(StudioDragTick, 16)
    SetTimer(StudioRedrawAll, -150)
}
StudioRedrawAll(*) {
    global studioStyles
    for hwnd, style in studioStyles {
        if DllCall("IsWindowVisible", "Ptr", hwnd) {
            DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", false)
            DllCall("UpdateWindow", "Ptr", hwnd)
        }
    }
}
StudioGhostHitTest(wParam, lParam, msg, hwnd) {
    global app
    if app.Has("dragGhost") && hwnd = app["dragGhost"].Hwnd
        return -1
}
StudioPoint() {
    p := Buffer(8, 0)
    DllCall("GetCursorPos", "Ptr", p)
    return p
}
StudioWindowAt(p) => DllCall("WindowFromPoint", "Int64", NumGet(p,0,"Int64"), "Ptr")
StudioKeyAt(hwnd) {
    global app
    for code, ctrl in app["keyControls"]
        if ctrl.Hwnd = hwnd
            return code
    return ""
}
StudioRect(hwnd) {
    r := Buffer(16, 0)
    DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", r)
    return r
}
StudioTargetAt(x, y) {
    global app
    if !WinActive("ahk_id " app["gui"].Hwnd)
        return ""
    for code, ctrl in app["keyControls"] {
        if !DllCall("IsWindowVisible", "Ptr", ctrl.Hwnd)
            continue
        r := StudioRect(ctrl.Hwnd)
        if x >= NumGet(r,0,"Int") && x < NumGet(r,8,"Int") && y >= NumGet(r,4,"Int") && y < NumGet(r,12,"Int")
            return code
    }
    return ""
}
StudioMessagePoint(hwnd, lp) {
    p := Buffer(8, 0)
    x := lp & 0xFFFF, y := (lp >> 16) & 0xFFFF
    NumPut("Int", x >= 0x8000 ? x-0x10000 : x, p, 0)
    NumPut("Int", y >= 0x8000 ? y-0x10000 : y, p, 4)
    DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", p)
    return p
}
StudioSubclass(hwnd, msg, wp, lp, subclassId, data) {
    global app
    if msg = 0x201 && app["devicePage"] = "keyboard" {
        code := StudioKeyAt(hwnd)
        if code != "" || app["dragActions"].Has(hwnd) {
            p := StudioMessagePoint(hwnd, lp)
            value := code != "" ? code : app["dragActions"][hwnd]
            app["dragPending"] := {value:value, x:NumGet(p,0,"Int"), y:NumGet(p,4,"Int"), started:false}
        }
    } else if msg = 0x200 && app.Has("dragPending") && (wp & 1) {
        p := StudioMessagePoint(hwnd, lp)
        StudioDragMove(NumGet(p,0,"Int"), NumGet(p,4,"Int"))
    } else if msg = 0x202 && app.Has("dragPending") {
        p := StudioMessagePoint(hwnd, lp)
        x := NumGet(p,0,"Int"), y := NumGet(p,4,"Int")
        StudioDragMove(x, y)
        pending := app["dragPending"]
        if pending.started {
            target := StudioTargetAt(x, y), value := pending.value
            StudioDragEnd()
            DllCall("SendMessage", "Ptr", hwnd, "UInt", 0xF3, "Ptr", 0, "Ptr", 0)
            DllCall("ReleaseCapture")
            if target != "" && target != value
                SetTimer(ApplyVisualAction.Bind(target, value), -1)
            return 0
        }
        app.Delete("dragPending")
    } else if (msg = 0x215 || msg = 0x1F) && app.Has("dragPending")
        StudioDragEnd()
    return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", msg, "Ptr", wp, "Ptr", lp, "Ptr")
}
StudioDragMove(x, y) {
    global app
    pending := app["dragPending"]
    if !pending.started && Abs(x-pending.x) <= 5 && Abs(y-pending.y) <= 5
        return
    if !pending.started {
        pending.started := true
        label := pending.value = "BLOCK" || pending.value = "HANGUL" || pending.value = "START" ? ActionLabel(pending.value) : VisualKeyName(pending.value)
        app["dragGhostText"].Text := label
        app["dragGhost"].Show("NA")
    }
    target := StudioTargetAt(x, y)
    width := 116, height := 36, tx := x+14, ty := y+14
    if target != "" {
        r := StudioRect(app["keyControls"][target].Hwnd)
        left := NumGet(r,0,"Int"), top := NumGet(r,4,"Int")
        width := Max(24, NumGet(r,8,"Int")-left-4), height := Max(24, NumGet(r,12,"Int")-top-4)
        tx := left+2, ty := top+2
    }
    if !app.Has("dragHover") || app["dragHover"] != target {
        app["dragHover"] := target
        PaintKeyboard()
    }
    app["dragGhostText"].Move(0, 0, width, height)
    DllCall("SetWindowPos", "Ptr", app["dragGhost"].Hwnd, "Ptr", -1, "Int", tx, "Int", ty, "Int", width, "Int", height, "UInt", 0x10)
}
StudioDragEnd() {
    global app
    if app.Has("dragPending")
        app.Delete("dragPending")
    app["dragGhost"].Hide()
    if app.Has("dragHover") {
        app.Delete("dragHover")
        PaintKeyboard()
    }
}
StudioDragTick(*) {
    global app, studioStyles, studioHover
    if app.Has("dragPending") && (GetKeyState("Escape", "P") || app["devicePage"] != "keyboard") {
        StudioDragEnd()
        DllCall("ReleaseCapture")
    }
    p := StudioPoint(), hwnd := StudioWindowAt(p)
    hover := studioStyles.Has(hwnd) ? hwnd : 0
    if hover != studioHover {
        old := studioHover, studioHover := hover
        if old
            DllCall("InvalidateRect", "Ptr", old, "Ptr", 0, "Int", false)
        if hover
            DllCall("InvalidateRect", "Ptr", hover, "Ptr", 0, "Int", false)
    }
}

; A short-lived, system-wide InputHook suppresses the captured keys while the
; editor is focused. Raw Input alone cannot suppress physical input.
ArmVisualCapture(source) {
    global app
    StopMode()
    if app["devicePage"] != "keyboard" || !WinActive("ahk_id " app["gui"].Hwnd)
        return
    capture := Map("source",source,"down",Map(),"result","","cancel",false)
    hook := InputHook("L0")
    hook.KeyOpt("{All}", "NS")
    hook.OnKeyDown := VisualCaptureDown
    hook.OnKeyUp := VisualCaptureUp
    app["visualCapture"] := capture
    app["visualHook"] := hook
    hook.Start()
    SetTimer(VisualCaptureFocus, 50)
    SetNotice("키를 드래그하거나 실제 키를 누르세요 · Esc 취소")
}

VisualCaptureStep(capture, code, pressed) {
    down := capture["down"]
    if pressed {
        if down.Has(code)
            return
        if code = "01" {
            capture["cancel"] := true
            down[code] := true
            return
        }
        hasNonModifier := false
        for held in down
            if !IsMod(held)
                hasNonModifier := true
        if !hasNonModifier
            capture["result"] := Chord(code, down)
        down[code] := true
    } else if down.Has(code)
        down.Delete(code)
}

VisualCaptureDown(hook, vk, sc) {
    global app
    if !app.Has("visualCapture") || !sc
        return
    VisualCaptureStep(app["visualCapture"], Hex(sc), true)
}

VisualCaptureUp(hook, vk, sc) {
    global app
    if !app.Has("visualCapture") || !sc
        return
    capture := app["visualCapture"]
    VisualCaptureStep(capture, Hex(sc), false)
    if !capture["down"].Count {
        source := capture["source"], result := capture["result"], cancelled := capture["cancel"]
        StopVisualCapture()
        if !cancelled && result != ""
            ApplyVisualAction(source, result)
        else
            SetNotice("키 감지를 취소했습니다.")
    }
}

VisualCaptureFocus() {
    global app
    if !app.Has("visualCapture") || !WinActive("ahk_id " app["gui"].Hwnd) || app["devicePage"] != "keyboard"
        StopVisualCapture()
}

StopVisualCapture() {
    global app
    SetTimer(VisualCaptureFocus, 0)
    if app.Has("visualHook") {
        app["visualHook"].Stop()
        app.Delete("visualHook")
    }
    if app.Has("visualCapture")
        app.Delete("visualCapture")
}
