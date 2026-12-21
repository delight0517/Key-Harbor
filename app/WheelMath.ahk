; AHK v2 reports wheel distance in units of 120 per notch.
; Accumulate scaled distance until a full output notch is available.
ScaleWheelDelta(delta, speed, &remainder) {
    total := remainder + Max(0, delta) * speed
    ticks := Floor(total / 12000)
    remainder := Mod(total, 12000)
    return ticks
}

