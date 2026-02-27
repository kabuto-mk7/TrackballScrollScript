#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook True
#MaxThreadsPerHotkey 1

; =======================
;      TUNING
; =======================
decisionDelayMs := 35      ; tiny delay to decide: normal click vs chord (25–45 sweet spot)
chordWindowMs   := 90      ; max time between presses to count as chord
tapMaxTimeMs    := 250     ; chord released within this time (and no scroll) => middle click

scrollSpeed     := 0.60
deadzone        := 1
moveThreshold   := 4
pollInterval    := 10

invertVertical  := false
enableHorizontal := true

; =======================
;      STATE
; =======================
global chordDown := false
global didScroll := false
global startTick := 0
global startX := 0, startY := 0
global lastX := 0, lastY := 0
global accX := 0.0, accY := 0.0

; pending/pass-through for each button
global l_pending := false, r_pending := false
global l_pass := false,    r_pass := false
global l_downTick := 0,    r_downTick := 0

; =======================
;   BUTTON INTERCEPTS
; =======================

*$LButton::
{
    global l_pending, l_pass, l_downTick, decisionDelayMs
    if chordDown
        return

    l_downTick := A_TickCount
    l_pending := true
    l_pass := false

    ; give a tiny window to see if R joins (chord)
    SetTimer(DecideLDown, -decisionDelayMs)

    TryStartChord()
}

*$RButton::
{
    global r_pending, r_pass, r_downTick, decisionDelayMs
    if chordDown
        return

    r_downTick := A_TickCount
    r_pending := true
    r_pass := false

    SetTimer(DecideRDown, -decisionDelayMs)

    TryStartChord()
}

*$LButton Up::
{
    global l_pending, l_pass

    if chordDown {
        EndChordMaybe()
        return
    }

    ; If we never let it pass through, treat as a normal click (no noticeable delay)
    if l_pending {
        l_pending := false
        Click "Left"
        return
    }

    if l_pass {
        l_pass := false
        Send "{LButton Up}"
    }
}

*$RButton Up::
{
    global r_pending, r_pass

    if chordDown {
        EndChordMaybe()
        return
    }

    if r_pending {
        r_pending := false
        Click "Right"
        return
    }

    if r_pass {
        r_pass := false
        Send "{RButton Up}"
    }
}

DecideLDown() {
    global l_pending, l_pass
    ; If still pending and chord didn't start, allow normal left-drag etc
    if l_pending && !chordDown {
        l_pending := false
        l_pass := true
        Send "{LButton Down}"
    }
}

DecideRDown() {
    global r_pending, r_pass
    if r_pending && !chordDown {
        r_pending := false
        r_pass := true
        Send "{RButton Down}"
    }
}

; =======================
;     CHORD LOGIC
; =======================

TryStartChord() {
    global chordDown, l_pending, r_pending, l_pass, r_pass
    global l_downTick, r_downTick, chordWindowMs

    if chordDown
        return

    ; Only start chord if BOTH are currently down AND neither has been passed through yet
    if GetKeyState("LButton","P") && GetKeyState("RButton","P")
        && !l_pass && !r_pass
    {
        ; Ensure presses were close enough in time
        dt := Abs(l_downTick - r_downTick)
        if (dt <= chordWindowMs) {
            StartChord()
        }
    }
}

StartChord() {
    global chordDown, didScroll, startTick
    global startX, startY, lastX, lastY, accX, accY
    global l_pending, r_pending, l_pass, r_pass
    global pollInterval

    chordDown := true
    didScroll := false
    startTick := A_TickCount

    ; Cancel any pending normal-click decisions
    l_pending := false
    r_pending := false

    ; If anything somehow got passed through, release it immediately
    if l_pass {
        l_pass := false
        Send "{LButton Up}"
    }
    if r_pass {
        r_pass := false
        Send "{RButton Up}"
    }

    MouseGetPos &startX, &startY
    lastX := startX
    lastY := startY
    accX := 0.0
    accY := 0.0

    SetTimer(ScrollPoll, pollInterval)
}

ScrollPoll() {
    global chordDown, didScroll
    global startX, startY, lastX, lastY, accX, accY
    global scrollSpeed, deadzone, moveThreshold
    global invertVertical, enableHorizontal

    if !chordDown {
        SetTimer(ScrollPoll, 0)
        return
    }

    ; if either released, stop polling (EndChordMaybe handles final action)
    if !GetKeyState("LButton","P") || !GetKeyState("RButton","P") {
        SetTimer(ScrollPoll, 0)
        return
    }

    MouseGetPos &curX, &curY
    dx := curX - lastX
    dy := curY - lastY
    lastX := curX
    lastY := curY

    if (Abs(dx) <= deadzone)
        dx := 0
    if (Abs(dy) <= deadzone)
        dy := 0

    if !didScroll {
        if (Abs(curX-startX) + Abs(curY-startY) >= moveThreshold)
            didScroll := true
        else
            return
    }

    accY += dy * scrollSpeed
    accX += dx * scrollSpeed

    while Abs(accY) >= 6 {
        step := (accY > 0) ? 1 : -1
        accY -= step * 6
        if invertVertical
            step := -step
        Send step > 0 ? "{WheelDown}" : "{WheelUp}"
    }

    if enableHorizontal {
        while Abs(accX) >= 8 {
            step := (accX > 0) ? 1 : -1
            accX -= step * 8
            Send step > 0 ? "{WheelRight}" : "{WheelLeft}"
        }
    }
}

EndChordMaybe() {
    global chordDown, didScroll, startTick, tapMaxTimeMs

    ; only finalize when BOTH are up
    if GetKeyState("LButton","P") || GetKeyState("RButton","P")
        return

    chordDown := false
    SetTimer(ScrollPoll, 0)

    elapsed := A_TickCount - startTick
    if (!didScroll && elapsed <= tapMaxTimeMs) {
        Click "Middle"
    }
}