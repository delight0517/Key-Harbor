#Requires AutoHotkey v2.0

AssertWheel(condition, label) {
    if !condition
        throw Error(label)
}
try {
    r := 0
    AssertWheel(ScaleWheelDelta(120, 100, &r) = 1 && r = 0, "normal notch")
    r := 0
    AssertWheel(ScaleWheelDelta(120, 25, &r) = 0, "quarter notch")
    AssertWheel(ScaleWheelDelta(120, 25, &r) = 0, "half notch")
    AssertWheel(ScaleWheelDelta(120, 25, &r) = 0, "three quarters")
    AssertWheel(ScaleWheelDelta(120, 25, &r) = 1 && r = 0, "quarter accumulation")
    r := 0
    AssertWheel(ScaleWheelDelta(240, 100, &r) = 2, "fast wheel")
    r := 0
    AssertWheel(ScaleWheelDelta(30, 100, &r) = 0, "high resolution")
    AssertWheel(ScaleWheelDelta(90, 100, &r) = 1 && r = 0, "high resolution accumulation")
    r := 0
    AssertWheel(ScaleWheelRaw(120, 100, &r) = 120 && r = 0, "raw normal")
    AssertWheel(ScaleWheelRaw(-30, 25, &r) = -7 && r = -50, "raw negative")
    AssertWheel(ScaleWheelRaw(-30, 25, &r) = -8 && r = 0, "raw accumulation")
    AssertWheel(ScaleWheelRaw(30, 200, &r) = 60 && r = 0, "raw high resolution")
    FileAppend("Scroll tests passed\n", "*")
    ExitApp(0)
} catch as e {
    FileAppend(e.Message "\n", "*")
    ExitApp(1)
}

#Include ..\app\WheelMath.ahk
