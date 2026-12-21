; AHK v2 reports wheel distance in units of 120 per notch.
; Accumulate scaled distance until a full output notch is available.
ScaleWheelDelta(delta, speed, &remainder) {
    total := remainder + Max(0, delta) * speed
    ticks := Floor(total / 12000)
    remainder := Mod(total, 12000)
    return ticks
}
ScaleWheelRaw(delta, speed, &remainder) {
    scaled := delta * speed + remainder
    output := scaled < 0 ? -Floor(-scaled / 100) : Floor(scaled / 100)
    remainder := scaled - output * 100
    return output
}

