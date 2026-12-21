; Local, same-user request bridge for the stdio MCP server.

AgentValue(file, key, fallback := "") => IniRead(file, "Request", key, fallback)
AgentClean(value) => RegExReplace(value, "[\r\n]", " ")
AgentIndex(map, index) {
    if !RegExMatch(index, "^[1-9][0-9]{0,3}$")
        throw Error("Invalid device index")
    i := 0
    for key, value in map
        if ++i = Integer(index)
            return key
    throw Error("Device index not found")
}

ProcessAgentRequests(*) {
    global HarborData
    static busy := false
    if busy
        return
    dir := HarborData "\AgentBridge"
    if !DirExist(dir)
        DirCreate(dir)
    static lastBeat := 0
    if A_TickCount - lastBeat > 2000 || !lastBeat {
        try FileDelete(dir "\heartbeat")
        FileAppend("alive", dir "\heartbeat", "UTF-8-RAW")
        lastBeat := A_TickCount
    }
    busy := true
    try {
        Loop Files dir "\*.req", "F" {
            if !RegExMatch(A_LoopFileName, "^[a-f0-9]{32}\.req$")
                continue
            file := A_LoopFileFullPath
            response := SubStr(file, 1, -4) ".res"
            temp := response ".tmp"
            try {
                FileAppend(Chr(0xFEFF), temp, "UTF-16-RAW")
                if StrCompare(AgentValue(file, "Expires"), A_NowUTC) < 0
                    throw Error("Request expired")
                AgentDispatch(file, temp)
                IniWrite("ok", temp, "Result", "Status")
            } catch as e {
                try IniWrite(AgentClean(e.Message), temp, "Result", "Error")
                try IniWrite("error", temp, "Result", "Status")
            } finally {
                try FileMove(temp, response, 1)
                try FileDelete(file)
            }
        }
    } finally busy := false
}

AgentDispatch(file, out) {
    global app, HarborData
    op := AgentValue(file, "Operation")
    id := AgentValue(file, "Profile", app["profile"])
    if op = "ui_state" {
        text := "[Result]`nProfile=" app["profile"] "`nMappingMode=" app["mode"] "`nVertical=" app["mouseReverse"] "`nHorizontal=" app["mouseReverseHorizontal"] "`nSpeed=" app["scrollSpeed"] "`nWheelActive=" (app.Has("wheelHook") && app["wheelHook"] ? 1 : 0) "`n"
        for id, p in app["profiles"]
            text .= "[Profile:" id "]`nName=" AgentClean(p["name"]) "`nUser=" AgentClean(p["user"]) "`n"
        text .= "[Keys]`n"
        for code, label in app["keys"]
            text .= code "=" AgentClean(label) "`n"
        text .= "[Rules]`n"
        for src, dst in app["template"]
            text .= src "=" dst "`n"
        FileAppend(text, out, "UTF-16-RAW")
        return
    }
    if op = "ui_mouse" {
        v := AgentValue(file, "Vertical"), h := AgentValue(file, "Horizontal"), speed := AgentValue(file, "Speed")
        if (v != "0" && v != "1") || (h != "0" && h != "1") || !IsNumber(speed) || Integer(speed) < 25 || Integer(speed) > 200
            throw Error("Invalid mouse settings")
        IniWrite(v, HarborData "\\Settings.ini", "Mouse", "ReverseVertical")
        IniWrite(h, HarborData "\\Settings.ini", "Mouse", "ReverseHorizontal")
        IniWrite(Integer(speed), HarborData "\\Settings.ini", "Mouse", "ScrollSpeed")
        app["mouseReverse"] := Integer(v), app["mouseReverseHorizontal"] := Integer(h), app["scrollSpeed"] := Integer(speed)
        if app.Has("wheelRemainders")
            app["wheelRemainders"]["v"] := 0, app["wheelRemainders"]["h"] := 0
        UpdateMouseButton()
        return
    }
    if op = "ui_exit" {
        SetTimer(ExitHarbor, -300)
        return
    }
    if op = "status" {
        IniWrite(app["profile"], out, "Result", "Profile")
        IniWrite(app["mode"], out, "Result", "MappingMode")
        IniWrite(app["mouseReverse"] ? "true" : "false", out, "Result", "Vertical")
        IniWrite(app["mouseReverseHorizontal"] ? "true" : "false", out, "Result", "Horizontal")
        IniWrite(app["dirty"] ? "true" : "false", out, "Result", "Unsaved")
        return
    }
    if op = "profiles" {
        i := 0
        for key, p in app["profiles"] {
            section := "Profile" (++i)
            IniWrite(key, out, section, "Id")
            IniWrite(AgentClean(p["name"]), out, section, "Name")
            IniWrite(AgentClean(p["user"]), out, section, "User")
        }
        IniWrite(i, out, "Result", "Count")
        return
    }
    if op = "devices" {
        i := 0
        for key, dev in app["available"] {
            section := "Available" (++i)
            IniWrite(AgentClean(dev["name"]), out, section, "Name")
            IniWrite(dev["kind"] = "A" ? "interception" : "detection-only", out, section, "Kind")
        }
        IniWrite(i, out, "Result", "AvailableCount")
        if app["profiles"].Has(id) {
            i := 0
            for key, dev in app["profiles"][id]["devices"] {
                section := "Attached" (++i)
                IniWrite(AgentClean(dev["name"]), out, section, "Name")
                IniWrite(dev["kind"] = "A" ? "interception" : "detection-only", out, section, "Kind")
            }
            IniWrite(i, out, "Result", "AttachedCount")
        }
        return
    }
    if op = "mouse" {
        for field in ["Vertical", "Horizontal"] {
            value := AgentValue(file, field, "keep")
            if value = "keep"
                continue
            if value != "true" && value != "false"
                throw Error("Invalid mouse setting")
        }
        for field in ["Vertical", "Horizontal"] {
            value := AgentValue(file, field, "keep")
            if value = "keep"
                continue
            on := value = "true"
            if field = "Vertical" {
                app["mouseReverse"] := on
                IniWrite(on, HarborData "\Settings.ini", "Mouse", "ReverseVertical")
            } else {
                app["mouseReverseHorizontal"] := on
                IniWrite(on, HarborData "\Settings.ini", "Mouse", "ReverseHorizontal")
            }
        }
        UpdateMouseButton()
        SetNotice("AI 연결에서 마우스 설정을 저장했습니다.")
        return
    }
    if op = "stop" {
        StopMode()
        IniWrite("0", HarborData "\Settings.ini", "Mapping", "AutoStart")
        return
    }
    if op = "start" {
        scope := AgentValue(file, "Scope")
        if scope != "global" && scope != "device"
            throw Error("Scope must be global or device")
        persist := AgentValue(file, "Persist", "false")
        if persist != "true" && persist != "false"
            throw Error("Invalid persist setting")
        if persist = "true" && scope != "global"
            throw Error("Automatic startup is available for global scope only")
        if app["dirty"]
            throw Error("Save or discard the unsaved UI changes first")
        if app["mode"] != "off"
            StopMode()
        if scope = "global" {
            app["selected"] := ""
            RefreshRules()
            StartGlobalMapping()
            if app["mode"] != "global"
                throw Error("Global mapping could not start")
        } else {
            ids := CurrentIds()
            if !app["devices"].Count
                throw Error("Attach a keyboard with Interception first")
            for key, dev in app["devices"] {
                if dev["kind"] != "A" || !ids.Has(key)
                    throw Error("All attached devices require Interception")
                app["selected"] := key
            }
            RefreshRules()
            ToggleMapping()
            if app["mode"] != "active"
                throw Error("Device mapping could not start")
        }
        IniWrite(persist = "true" ? "1" : "0", HarborData "\Settings.ini", "Mapping", "AutoStart")
        return
    }
    if op = "get" {
        if !app["profiles"].Has(id)
            throw Error("Profile not found")
        p := app["profiles"][id]
        rules := id = app["profile"] ? app["template"] : p["template"]
        device := AgentValue(file, "Device")
        if device != "" {
            key := AgentIndex(p["devices"], device)
            rules := id = app["profile"] ? app["devices"][key]["rules"] : p["devices"][key]["rules"]
        }
        for src, dst in rules
            IniWrite(dst, out, "Rules", src)
        layer := id = app["profile"] ? app["layer"] : (p.Has("layer") ? p["layer"] : Map())
        for src, dst in layer
            IniWrite(dst, out, "LayerRules", src)
        IniWrite(id = app["profile"] ? app["layerTrigger"] : (p.Has("trigger") ? p["trigger"] : ""), out, "Result", "Trigger")
        return
    }
    if app["dirty"]
        throw Error("Save or discard the unsaved UI changes first")
    if op = "create" {
        name := Trim(AgentValue(file, "Name")), user := Trim(AgentValue(file, "User", "Local user"))
        if name = "" || user = "" || StrLen(name) > 80 || StrLen(user) > 80
            throw Error("Invalid profile name or user")
        AgentStopForEdit()
        id := NewId()
        app["profiles"][id] := Map("name",name,"user",user,"devices",Map(),"template",Map())
        WriteProfile(id)
        app["profile"] := id
        LoadWorking(), RememberProfile(), UpdateProfiles(), RefreshRules()
        IniWrite(id, out, "Result", "Profile")
        return
    }
    if !app["profiles"].Has(id)
        throw Error("Profile not found")
    if op = "select" {
        AgentStopForEdit()
        app["profile"] := id
        LoadWorking(), RememberProfile(), UpdateProfiles(), RefreshRules()
        return
    }
    if op != "set" && op != "remove" && op != "layer" && op != "layer_remove" && op != "trigger" && op != "rename" && op != "attach" && op != "detach"
        throw Error("Unknown operation")
    p := app["profiles"][id]
    if op = "rename" {
        name := Trim(AgentValue(file, "Name")), user := Trim(AgentValue(file, "User"))
        if name = "" || user = "" || StrLen(name) > 80 || StrLen(user) > 80
            throw Error("Invalid profile name or user")
    } else if op = "attach" || op = "detach" {
        key := AgentIndex(op = "attach" ? app["available"] : p["devices"], AgentValue(file, "Device"))
        if op = "attach" && app["available"][key]["ambiguous"]
            throw Error("Ambiguous device cannot be attached")
        if op = "attach" && p["devices"].Has(key)
            throw Error("Device already attached")
    } else if op = "trigger" {
        src := AgentValue(file, "Source")
        if src != "" && !AgentSource(src, true)
            throw Error("Invalid layer trigger")
    } else {
        src := AgentValue(file, "Source"), dst := AgentValue(file, "Action")
        if !AgentSource(src, op = "layer" || op = "layer_remove")
            throw Error("Invalid source key")
        if op != "remove" && op != "layer_remove" && !(dst = "BLOCK" || dst = "HANGUL" || dst = "START" || app["keys"].Has(dst))
            throw Error("Invalid action")
        device := AgentValue(file, "Device")
        if device != "" {
            if op = "layer" || op = "layer_remove"
                throw Error("Layer rules are shared by the profile")
            key := AgentIndex(p["devices"], device)
        }
    }
    AgentStopForEdit()
    if op = "rename" {
        p["name"] := name, p["user"] := user
    } else if op = "attach" || op = "detach" {
        devices := id = app["profile"] ? app["devices"] : p["devices"]
        if op = "attach" {
            dev := app["available"][key].Clone()
            dev["rules"] := (id = app["profile"] ? app["template"] : p["template"]).Clone()
            devices[key] := dev
        } else
            devices.Delete(key)
    } else {
        if op = "trigger" {
            if id = app["profile"]
                app["layerTrigger"] := src
            else
                p["trigger"] := src
        } else {
            isLayer := op = "layer" || op = "layer_remove"
            if device != ""
                rules := id = app["profile"] ? app["devices"][key]["rules"] : p["devices"][key]["rules"]
            else if id = app["profile"]
                rules := isLayer ? app["layer"] : app["template"]
            else {
                if !p.Has("layer")
                    p["layer"] := Map()
                rules := isLayer ? p["layer"] : p["template"]
            }
            if op = "remove" || op = "layer_remove" {
                if rules.Has(src)
                    rules.Delete(src)
            } else
                rules[src] := dst
        }
    }
    if id = app["profile"]
        SaveProfile()
    else
        WriteProfile(id)
    UpdateProfiles(), RefreshRules()
    SetNotice("AI 연결에서 프로필을 저장했습니다. 매핑은 일시 중지 상태입니다.")
}

AgentStopForEdit() {
    global HarborData
    StopMode()
    IniWrite("0", HarborData "\Settings.ini", "Mapping", "AutoStart")
}

AgentAutoStart() {
    global app
    if app["mode"] != "off" || app["dirty"]
        return
    app["selected"] := ""
    RefreshRules()
    StartGlobalMapping()
}

AgentSource(src, single := false) {
    global app
    if !ValidSource(src) || (single && InStr(src, "+"))
        return false
    seen := Map()
    for code in StrSplit(src, "+") {
        if !app["keys"].Has(code) || seen.Has(code)
            return false
        seen[code] := true
    }
    return src != "1D+38+58" && src != "38+1D+58"
}
