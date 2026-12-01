#Requires AutoHotkey v2.0
#SingleInstance Force

;@Ahk2Exe-SetName ACS (Axis Control System)
;@Ahk2Exe-SetDescription ACS (Axis Control System)
;@Ahk2Exe-SetVersion 2.0.0.0
;@Ahk2Exe-SetCompanyName Chicoza
;@Ahk2Exe-SetCopyright Made by Chicoza
;@Ahk2Exe-UpdateManifest 1

SendMode "Input"
SetKeyDelay -1, -1
ProcessSetPriority "High"

; ============================================================
; ACS 2.0 - Axis Control System
; ============================================================
; Normal axes use pulse-density modulation.
; Hinge axes use an estimated-position controller.
;
; IMPORTANT:
; ACS cannot read the actual hinge angle from the game.
; The displayed hinge position is an estimate.
; Centre the hinge in-game, then use Reset estimate.
; ============================================================

class Channel {
    key := ""
    strength := 0.0
    acc := 0.0
    down := false
    heldKey := ""
}

class Binding {
    down := false
    heldKey := ""
    __New(input, key := "") {
        this.input := input
        this.key := key
    }
}

class AxisProfile {
    raw := 50.0
    out := 0.0
    avail := false
    smoothNeg := 0.0
    smoothPos := 0.0
    row := ""
    hingeRow := ""

    hingeMode := false
    hingeSpeed := 1.0
    hingeNegMax := 45.0
    hingePosMax := 45.0
    hingeAutoReturn := true

    hingeAngle := 0.0
    hingeTarget := 0.0
    hingeLastTick := 0
    hingePulseAccumulator := 0.0

    __New(name, device, axis, mode, deadzone, negKey, posKey, invert, enabled) {
        this.name := name
        this.device := device
        this.axis := axis
        this.mode := mode
        this.deadzone := deadzone
        this.invert := invert
        this.enabled := enabled
        this.neg := Channel()
        this.pos := Channel()
        this.neg.key := negKey
        this.pos.key := posKey
    }
}

class ButtonDevice {
    binds := []
    rows := []
    idEdit := ""
    zone := ""
    flashText := ""
    flashUntil := 0
    __New(name, id, iniId, section, legacyId) {
        this.name := name
        this.id := id
        this.iniId := iniId
        this.section := section
        this.legacyId := legacyId
    }
}

class KeySlot {
    target := ""
    ih := ""

    __New(gui, opts) {
        this.btn := gui.AddButton(opts, "(none)")
        this.btn.OnEvent("Click", ObjBindMethod(this, "Capture"))
    }

    Refresh() {
        k := IsObject(this.target) ? this.target.key : ""
        this.btn.Text := (k = "") ? "(none)" : k
    }

    Set(key) {
        if IsObject(this.target)
            this.target.key := key
        this.Refresh()
        SetTimer(SaveLastSession, -1500)
    }

    Capture(*) {
        global App
        if IsObject(App.ActiveSlot)
            App.ActiveSlot.Cancel()
        App.ActiveSlot := this
        this.btn.Text := "Press a key..."
        ih := InputHook("T8 I1")
        ih.KeyOpt("{All}", "NS")
        ih.OnKeyDown := ObjBindMethod(this, "OnKey")
        ih.OnEnd := ObjBindMethod(this, "OnEnd")
        this.ih := ih
        ih.Start()
    }

    Cancel() {
        if IsObject(this.ih) {
            try this.ih.Stop()
        }
    }

    OnKey(ih, vk, sc) {
        name := GetKeyName(Format("vk{:02X}sc{:03X}", vk, sc))
        if (name = "Backspace" || name = "Delete")
            this.Set("")
        else if (name != "" && name != "Escape")
            this.Set(name)
        ih.Stop()
    }

    OnEnd(ih) {
        global App
        ; Ignore the end of an older capture on this same button.
        if (ih != this.ih)
            return
        if (App.ActiveSlot == this)
            App.ActiveSlot := ""
        this.Refresh()
    }
}

; ------------------------- SETTINGS -------------------------

global App := {}
App.PollRate := 5
App.DisplayRate := 33
App.AutoApplyRate := 500
App.SmoothFactor := 0.35
App.MaxAxes := 10
App.MaxButtonRows := 36
App.AxisLetters := "XYZRUV"

App.running := false
App.periodActive := false
App.configOpen := false
App.stickVisible := true
App.lastSig := ""
App.pdmTicks := 0
App.pdmStamp := A_TickCount
App.pdmHz := 0
App.ActiveSlot := ""

App.KeyCount := Map()
App.KeyCount.CaseSense := false
App.Snap := Map()
App.Caps := Map()
App.PollIDs := []

App.Devs := [
    ButtonDevice("Stick", 1, "StickID", "StickButtons", 1),
    ButtonDevice("Throttle", 2, "ThrottleID", "ThrottleButtons", 2)
]

App.AxisProfiles := []
App.AllChannels := []

App.Name := "ACS"
App.FullName := "ACS (Axis Control System)"
App.Version := "2.0"
App.Author := "Chicoza"

App.DataDir := A_IsCompiled ? A_AppData "\ACS" : A_ScriptDir
if !DirExist(App.DataDir)
    DirCreate(App.DataDir)
App.SessionFile := App.DataDir "\LastSession.ini"

App.monitorGui := ""
App.stickGui := ""
App.configGui := ""
App.tabCtl := ""
App.startBtn := ""
App.monStatus := ""
App.monLabels := []
App.ball := ""
App.presetSearch := ""
App.presetList := ""
App.presetName := ""
App.presetStatus := ""
App.axisCountText := ""
App.virtualDevice := ""
App.virtualX := ""
App.virtualY := ""

; ------------------------- DEFAULT AXES ---------------------

AddAxisProfile("Stick X",      1, "X", "Centered", 5, "f", "h", false, true)
AddAxisProfile("Stick Y",      1, "Y", "Centered", 5, "t", "g", false, true)
AddAxisProfile("Throttle",     2, "Z", "Unipolar", 2, "",  "w", false, true)
AddAxisProfile("Rudder",       3, "Z", "Centered", 7, "a", "d", false, true)
AddAxisProfile("Left Brake",   3, "X", "Unipolar", 7, "",  "q", true,  true)
AddAxisProfile("Right Brake",  3, "Y", "Unipolar", 7, "",  "e", true,  true)
AddAxisProfile("Axis 7",       1, "R", "Centered", 5, "",  "",  false, false)
AddAxisProfile("Axis 8",       1, "U", "Centered", 5, "",  "",  false, false)
AddAxisProfile("Axis 9",       1, "V", "Centered", 5, "",  "",  false, false)
AddAxisProfile("Axis 10",      1, "X", "Centered", 5, "",  "",  false, false)

CreateMonitor()
CreateVirtualStick()
CreateConfig()

if FileExist(App.SessionFile) {
    try ReadSettings(App.SessionFile)
}

PushUI()
ApplyFromUI()
PushUI()

SetTimer(UpdateController, App.PollRate)
SetTimer(DisplayTick, App.DisplayRate)
SetTimer(AutoApply, App.AutoApplyRate)
OnExit(CleanupController)

A_IconTip := App.FullName " v" App.Version
A_TrayMenu.Add()
A_TrayMenu.Add("About " App.Name, (*) => ShowAbout())

; "*" lets these work even while ACS is holding Shift, Ctrl or Alt.
*F9::ToggleStickView()
*F10::ShowConfig()
*F11::StartController()
*F12::StopController()

; ============================================================
; GENERAL HELPERS
; ============================================================

AddAxisProfile(name, device, axis, mode, deadzone, negKey, posKey, invert, enabled) {
    global App
    p := AxisProfile(name, device, axis, mode, deadzone, negKey, posKey, invert, enabled)
    App.AxisProfiles.Push(p)
    App.AllChannels.Push(p.neg, p.pos)
}

AxisIndex(axis) {
    global App
    return InStr(App.AxisLetters, axis)
}

Clamp(value, low, high) {
    return Max(low, Min(high, value))
}

ReadInt(value, fallback) {
    return IsInteger(value) ? Integer(value) : fallback
}

ReadFloat(value, fallback) {
    return IsNumber(value) ? value + 0.0 : fallback
}

; High-resolution time in seconds (A_TickCount is too coarse for the hinge).
NowSeconds() {
    static freq := 0
    if !freq
        DllCall("QueryPerformanceFrequency", "Int64*", &freq)
    DllCall("QueryPerformanceCounter", "Int64*", &count := 0)
    return count / freq
}

SetText(ctrl, txt) {
    static cache := Map()
    h := ctrl.Hwnd
    if (!cache.Has(h) || cache[h] !== txt) {
        cache[h] := txt
        ctrl.Text := txt
    }
}

SetEdit(ctrl, value) {
    value := String(value)
    if (ctrl.Value !== value)
        ctrl.Value := value
}

SetEnabled(ctrl, enabled) {
    if (!!ctrl.Enabled != !!enabled)
        ctrl.Enabled := !!enabled
}

; ============================================================
; KEY OUTPUT
; ============================================================

SendKey(key, dir) {
    if (key != "")
        Send("{Blind}{" key " " dir "}")
}

SetHeld(owner, wantDown) {
    global App
    wantDown := !!wantDown
    if (owner.down = wantDown)
        return

    if wantDown {
        k := owner.key
        if (k = "")
            return
        owner.down := true
        owner.heldKey := k
        n := App.KeyCount.Get(k, 0)
        App.KeyCount[k] := n + 1
        if (n = 0)
            SendKey(k, "down")
    } else {
        k := owner.heldKey
        owner.down := false
        owner.heldKey := ""
        if (k = "")
            return
        n := App.KeyCount.Get(k, 0) - 1
        if (n <= 0) {
            if App.KeyCount.Has(k)
                App.KeyCount.Delete(k)
            SendKey(k, "up")
        } else {
            App.KeyCount[k] := n
        }
    }
}

ReleaseAll() {
    global App
    for p in App.AxisProfiles {
        SetHeld(p.neg, false)
        SetHeld(p.pos, false)
        p.neg.acc := 0
        p.pos.acc := 0
        p.hingePulseAccumulator := 0
    }
    for dev in App.Devs {
        for b in dev.binds
            SetHeld(b, false)
    }
    for k, n in App.KeyCount
        SendKey(k, "up")
    App.KeyCount.Clear()
}

; ============================================================
; JOYSTICK INPUT
; ============================================================

PollDevices() {
    global App
    for id in App.PollIDs
        PollJoy(id)
}

PollJoy(id) {
    global App

    if !App.Snap.Has(id) {
        App.Snap[id] := {
            ok: false,
            retry: 0,
            error: 0,
            buf: Buffer(52, 0),
            v: [50, 50, 50, 50, 50, 50],
            has: [false, false, false, false, false, false],
            buttons: 0,
            pov: -1
        }
    }

    s := App.Snap[id]

    if (!s.ok && A_TickCount < s.retry)
        return

    NumPut("UInt", 52, s.buf, 0)
    NumPut("UInt", 0xFF, s.buf, 4)

    result := DllCall(
        "winmm\joyGetPosEx",
        "UInt", id - 1,
        "Ptr", s.buf,
        "UInt"
    )

    if (result != 0) {
        s.ok := false
        s.error := result
        s.retry := A_TickCount + 500
        s.buttons := 0
        s.pov := -1
        s.has := [false, false, false, false, false, false]

        if App.Caps.Has(id)
            App.Caps.Delete(id)

        return
    }

    s.ok := true
    s.error := 0
    s.retry := 0

    c := GetCaps(id)
    offsets := [8, 12, 16, 20, 24, 28]

    Loop 6 {
        i := A_Index
        raw := NumGet(s.buf, offsets[i], "UInt")
        lo := c.lo[i]
        hi := c.hi[i]

        s.has[i] := (hi > lo)

        if s.has[i]
            s.v[i] := Clamp((raw - lo) * 100.0 / (hi - lo), 0, 100)
        else
            s.v[i] := 50
    }

    s.buttons := NumGet(s.buf, 32, "UInt")

    pov := NumGet(s.buf, 40, "UInt")
    s.pov := (pov > 36000) ? -1 : pov
}

GetCaps(id) {
    global App

    if App.Caps.Has(id)
        return App.Caps[id]

    c := {
        lo: [0, 0, 0, 0, 0, 0],
        hi: [65535, 65535, 65535, 65535, 65535, 65535]
    }

    buf := Buffer(728, 0)

    result := DllCall(
        "winmm\joyGetDevCapsW",
        "UPtr", id - 1,
        "Ptr", buf,
        "UInt", buf.Size,
        "UInt"
    )

    if (result = 0) {
        ; JOYCAPSW stores each min/max as a 32-bit UINT.
        ; Order: X, Y, Z, R, U, V (max follows min by 4 bytes).
        minOffsets := [68, 76, 84, 104, 112, 120]

        Loop 6 {
            i := A_Index
            c.lo[i] := NumGet(buf, minOffsets[i], "UInt")
            c.hi[i] := NumGet(buf, minOffsets[i] + 4, "UInt")
        }
    }

    App.Caps[id] := c
    return c
}

InputPressed(id, input) {
    global App
    s := App.Snap.Get(id, "")
    if (!IsObject(s) || !s.ok)
        return false

    if IsInteger(input)
        return !!((s.buttons >> (input - 1)) & 1)

    pov := s.pov
    if (pov < 0)
        return false

    switch input {
        case "PovU": return (pov <= 4500 || pov >= 31500)
        case "PovR": return (pov >= 4500 && pov <= 13500)
        case "PovD": return (pov >= 13500 && pov <= 22500)
        case "PovL": return (pov >= 22500 && pov <= 31500)
    }
    return false
}

ValidInput(input) {
    if IsInteger(input)
        return (input >= 1 && input <= 32)
    return (input = "PovU" || input = "PovR" || input = "PovD" || input = "PovL")
}

InputLabel(input) {
    switch input {
        case "PovU": return "Hat Up"
        case "PovR": return "Hat Right"
        case "PovD": return "Hat Down"
        case "PovL": return "Hat Left"
    }
    return "Button " input
}

HasBind(dev, input) {
    for b in dev.binds {
        if (b.input = input)
            return true
    }
    return false
}

FindNewInput(dev) {
    Loop 32 {
        if (InputPressed(dev.id, A_Index) && !HasBind(dev, A_Index))
            return String(A_Index)
    }
    for name in ["PovU", "PovR", "PovD", "PovL"] {
        if (InputPressed(dev.id, name) && !HasBind(dev, name))
            return name
    }
    return ""
}

; ============================================================
; AXIS PROCESSING
; ============================================================

Strength(value, deadzonePercent) {
    dz := deadzonePercent / 100
    if (value <= dz)
        return 0
    return Clamp((value - dz) / (1 - dz), 0, 1)
}

Smooth(cur, target) {
    global App
    if (target <= 0)
        return 0
    cur += (target - cur) * App.SmoothFactor
    return (Abs(target - cur) < 0.002) ? target : cur
}

ProcessAxis(p) {
    global App
    s := App.Snap.Get(p.device, "")
    i := AxisIndex(p.axis)
    p.avail := (IsObject(s) && s.ok && s.has[i])

    neg := 0.0
    pos := 0.0

    if p.avail {
        raw := s.v[i]
        p.raw := raw

        if (p.mode = "Centered") {
            c := (raw - 50) / 50
            if p.invert
                c := -c
            neg := Strength(-c, p.deadzone)
            pos := Strength(c, p.deadzone)
        } else {
            a := raw / 100
            if p.invert
                a := 1 - a
            pos := Strength(a, p.deadzone)
        }
    }

    if p.hingeMode {
        if p.avail {
            ; neg and pos already include the deadzone and inversion.
            p.hingeTarget := pos * p.hingePosMax - neg * p.hingeNegMax
        } else {
            p.hingeTarget := p.hingeAutoReturn ? 0 : p.hingeAngle
        }

        p.hingeTarget := Clamp(p.hingeTarget, -p.hingeNegMax, p.hingePosMax)
        p.out := p.hingeTarget / Max(p.hingePosMax, p.hingeNegMax)
        return
    }

    p.smoothNeg := Smooth(p.smoothNeg, neg)
    p.smoothPos := Smooth(p.smoothPos, pos)
    p.neg.strength := p.smoothNeg
    p.pos.strength := p.smoothPos
    p.out := p.smoothPos - p.smoothNeg
}

UpdateController() {
    global App
    Critical "On"
    PollDevices()

    for p in App.AxisProfiles {
        if p.enabled
            ProcessAxis(p)
    }

    if App.running
        UpdateButtons()
}

UpdateButtons() {
    global App
    for dev in App.Devs {
        for b in dev.binds
            SetHeld(b, (b.key != "") && InputPressed(dev.id, b.input))
    }
}

; ============================================================
; START / STOP AND HINGE CONTROL
; ============================================================

StartController() {
    global App
    if App.running
        return

    App.running := true
    App.Caps.Clear()

    for p in App.AxisProfiles {
        p.hingeLastTick := 0
        p.hingePulseAccumulator := 0
    }

    if !App.periodActive {
        DllCall("winmm\timeBeginPeriod", "UInt", 1)
        App.periodActive := true
    }

    SetTimer(UpdatePWM, 1)
    App.startBtn.Text := "Stop"
}

StopController() {
    global App
    wasRunning := App.running
    App.running := false
    SetTimer(UpdatePWM, 0)
    ReleaseAll()

    ; With the keys released, auto-return hinges go back to centre.
    if wasRunning {
        for p in App.AxisProfiles {
            if (p.hingeMode && p.hingeAutoReturn)
                p.hingeAngle := 0.0
        }
    }

    if App.periodActive {
        DllCall("winmm\timeEndPeriod", "UInt", 1)
        App.periodActive := false
    }

    App.startBtn.Text := "Start"
}

ToggleController() {
    global App
    if App.running
        StopController()
    else
        StartController()
}

UpdatePWM() {
    global App
    Critical "On"
    if !App.running
        return

    App.pdmTicks++

    for p in App.AxisProfiles {
        if p.enabled && p.hingeMode
            UpdateHinge(p)
    }

    for p in App.AxisProfiles {
        if !p.enabled || p.hingeMode
            continue

        for ch in [p.neg, p.pos] {
            if (ch.key = "") {
                if ch.down
                    SetHeld(ch, false)
                continue
            }

            s := ch.strength
            if (s < 0.002) {
                ch.acc := 0
                SetHeld(ch, false)
            } else if (s >= 0.999) {
                ch.acc := 0
                SetHeld(ch, true)
            } else {
                ch.acc += s
                if (ch.acc >= 1) {
                    ch.acc -= 1
                    SetHeld(ch, true)
                } else {
                    SetHeld(ch, false)
                }
            }
        }
    }
}

; One estimate update and one key decision per timer tick, so every
; key state really lasts as long as the estimate assumes it did.
UpdateHinge(p) {
    now := NowSeconds()
    dt := (p.hingeLastTick = 0) ? 0 : Clamp(now - p.hingeLastTick, 0, 0.10)
    p.hingeLastTick := now

    speed := Max(0.01, p.hingeSpeed) * 100.0
    returnSpeed := speed * 0.5

    ; Estimated movement from the key state since the previous tick.
    if p.pos.down {
        p.hingeAngle += speed * dt
    } else if p.neg.down {
        p.hingeAngle -= speed * dt
    } else if p.hingeAutoReturn {
        if (p.hingeAngle > 0)
            p.hingeAngle := Max(0, p.hingeAngle - returnSpeed * dt)
        else if (p.hingeAngle < 0)
            p.hingeAngle := Min(0, p.hingeAngle + returnSpeed * dt)
    }

    p.hingeAngle := Clamp(p.hingeAngle, -p.hingeNegMax, p.hingePosMax)

    error := p.hingeTarget - p.hingeAngle
    ; Never make the deadband smaller than most of one tick of travel,
    ; otherwise the hinge hunts back and forth around the target.
    deadband := Max(0.35, speed * dt * 0.75)

    if (Abs(error) <= deadband) {
        p.hingePulseAccumulator := 0
        SetHeld(p.neg, false)
        SetHeld(p.pos, false)
        return
    }

    direction := error > 0 ? 1 : -1
    distance := Abs(error)

    ; Convert position error into a requested angular velocity.
    ; This is deliberately conservative to reduce overshoot.
    desiredSpeed := Min(speed * 0.85, distance * 4.0)

    ; When moving away from zero, key-on time must also
    ; compensate for the passive return force.
    if (p.hingeAutoReturn && p.hingeAngle * direction >= 0)
        duty := (desiredSpeed + returnSpeed) / (speed + returnSpeed)
    else
        duty := desiredSpeed / speed

    p.hingePulseAccumulator += Clamp(duty, 0, 1)

    press := false
    if (p.hingePulseAccumulator >= 1) {
        p.hingePulseAccumulator -= 1
        press := true
    }

    if (direction > 0) {
        SetHeld(p.neg, false)
        SetHeld(p.pos, press)
    } else {
        SetHeld(p.pos, false)
        SetHeld(p.neg, press)
    }
}

ResetHingeEstimate(index, *) {
    global App
    p := App.AxisProfiles[index]
    p.hingeAngle := 0.0
    p.hingeTarget := 0.0
    p.hingePulseAccumulator := 0.0
    p.hingeLastTick := 0
    SetHeld(p.neg, false)
    SetHeld(p.pos, false)
    SetText(p.hingeRow.estimate, "0.0°")
    SetTimer(SaveLastSession, -1000)
}

ResetAllHingeEstimates(*) {
    global App
    for i, p in App.AxisProfiles {
        if p.hingeMode
            ResetHingeEstimate(i)
    }
}

; ============================================================
; MONITOR
; ============================================================

CreateMonitor() {
    global App
    App.monitorGui := Gui("+AlwaysOnTop", App.Name " v" App.Version " - Monitor")
    App.monitorGui.BackColor := "202020"
    App.monitorGui.SetFont("s9 cFFFFFF", "Segoe UI")
    App.monitorGui.AddText("x12 y10 w330 h20", "ACS - AXIS CONTROL SYSTEM  (F9: stick view)")
    App.monitorGui.AddButton("x12 y36 w105 h28", "Configuration").OnEvent("Click", (*) => ShowConfig())

    App.startBtn := App.monitorGui.AddButton("x125 y36 w105 h28", "Start")
    App.startBtn.OnEvent("Click", (*) => ToggleController())

    App.monitorGui.AddButton("x238 y36 w105 h28", "Close").OnEvent("Click", (*) => ExitApp())
    App.monStatus := App.monitorGui.AddText("x12 y72 w390 h36", "STOPPED")
    App.monLabels := []

    Loop App.MaxAxes
        App.monLabels.Push(App.monitorGui.AddText("x12 y" (114 + (A_Index - 1) * 20) " w390 h18", ""))

    App.monitorGui.OnEvent("Close", (*) => ExitApp())
    App.monitorGui.Show("x20 y100 w410 h" (126 + 6 * 20))
}

ResizeMonitor() {
    global App
    static last := 0
    n := 0
    for p in App.AxisProfiles {
        if p.enabled
            n++
    }
    if (n = last)
        return
    last := n
    App.monitorGui.Show("NA h" (126 + Max(n, 1) * 20))
}

DisplayTick() {
    global App

    n := 0

    for p in App.AxisProfiles {
        if !p.enabled
            continue

        n++

        if p.avail {
            if p.hingeMode {
                val := Round(p.raw, 1)
                    . " | target " . Round(p.hingeTarget, 1) . "°"
                    . " | estimate " . Round(p.hingeAngle, 1) . "°"
            } else {
                val := Round(p.raw, 1) . " | " . Round(p.out * 100) . "%"
            }
        } else {
            val := "NO SIGNAL"
        }

        SetText(App.monLabels[n], p.name . ": " . val)
    }

    Loop App.MaxAxes - n
        SetText(App.monLabels[n + A_Index], "")

    now := A_TickCount

    if (now - App.pdmStamp >= 500) {
        App.pdmHz := App.running
            ? Round(App.pdmTicks * 1000 / (now - App.pdmStamp))
            : 0

        App.pdmTicks := 0
        App.pdmStamp := now
    }

    stat := App.running
        ? ("RUNNING | controller " App.pdmHz " Hz")
        : "STOPPED"

    missing := ""

    for id in App.PollIDs {
        s := App.Snap.Get(id, "")

        if (!IsObject(s) || !s.ok) {
            err := IsObject(s) ? s.error : "Not polled"

            missing .= (missing = "" ? "" : " | ")
                . "Device " id
                . " (Windows error " err ")"
        }
    }

    if (missing != "")
        stat .= " | " missing

    SetText(App.monStatus, stat)

    UpdateVirtualStick()

    if App.configOpen {
        ScanBind()

        idx := App.tabCtl.Value

        if (idx <= 2) {
            dev := App.Devs[idx]

            for i, b in dev.binds
                SetText(dev.rows[i].live, InputPressed(dev.id, b.input) ? "1" : "0")
        } else if (idx = 4) {
            for p in App.AxisProfiles
                SetText(p.hingeRow.estimate, Round(p.hingeAngle, 1) "°")
        }
    }
}

; ============================================================
; VIRTUAL STICK
; ============================================================

CreateVirtualStick() {
    global App
    App.stickGui := Gui("+AlwaysOnTop +ToolWindow", App.Name " - Virtual Stick")
    App.stickGui.BackColor := "202020"
    App.stickGui.SetFont("s10 cFFFFFF", "Segoe UI")
    App.stickGui.AddText("x10 y8 w220 h22 Center", "VIRTUAL STICK")
    App.stickGui.AddText("x20 y35 w200 h200 Border Background202020", "")
    App.stickGui.SetFont("s20 cFF0000", "Segoe UI Symbol")
    App.ball := App.stickGui.AddText("x108 y123 w24 h24 Center BackgroundTrans", Chr(0x25CF))
    App.stickGui.OnEvent("Close", HideStick)
    App.stickGui.Show("x450 y100 w240 h255")
}

HideStick(*) {
    global App
    App.stickGui.Hide()
    App.stickVisible := false
    return 1
}

ToggleStickView() {
    global App
    if App.stickVisible {
        App.stickGui.Hide()
        App.stickVisible := false
    } else {
        App.stickGui.Show("NA")
        App.stickVisible := true
    }
}

UpdateVirtualStick() {
    global App
    static lx := -1, ly := -1

    if !App.stickVisible
        return

    dev := Clamp(App.virtualDevice.Value, 1, 16)
    xi := Max(1, App.virtualX.Value)
    yi := Max(1, App.virtualY.Value)

    s := App.Snap.Get(dev, "")
    xv := (IsObject(s) && s.ok) ? s.v[xi] : 50
    yv := (IsObject(s) && s.ok) ? s.v[yi] : 50

    x := 20 + Round(xv / 100 * 176)
    y := 35 + Round(yv / 100 * 176)

    if (x = lx && y = ly)
        return

    lx := x
    ly := y
    App.ball.Move(x, y)
    App.ball.Redraw()
}

; ============================================================
; CONFIGURATION WINDOW
; ============================================================

CreateConfig() {
    global App
    App.configGui := Gui("+AlwaysOnTop +ToolWindow -MinimizeBox +OwnDialogs", App.Name " - Configuration")
    App.configGui.BackColor := "202020"
    App.configGui.SetFont("s8 cFFFFFF", "Segoe UI")

    App.tabCtl := App.configGui.AddTab3("x8 y8 w760 h535",
        ["Stick Buttons", "Throttle Buttons", "Axis", "Hinge Control", "Save/Load", "Help", "About"])

    App.tabCtl.OnEvent("Change", RedrawAxis)

    App.tabCtl.UseTab(1)
    CreateButtonTab(App.Devs[1])

    App.tabCtl.UseTab(2)
    CreateButtonTab(App.Devs[2])

    App.tabCtl.UseTab(3)
    CreateAxisTab()

    App.tabCtl.UseTab(4)
    CreateHingeTab()

    App.tabCtl.UseTab(5)
    CreatePresetTab()

    App.tabCtl.UseTab(6)
    CreateHelpTab()

    App.tabCtl.UseTab(7)
    CreateAboutTab()

    App.tabCtl.UseTab()
    App.configGui.AddButton("x18 y555 w100 h28", "Close").OnEvent("Click", (*) => HideConfig())
    App.configGui.AddText("x130 y561 w600 h20", "Changes apply automatically.")
    App.configGui.OnEvent("Close", (*) => (HideConfig(), 1))

    RefreshPresetList()
}

ShowConfig() {
    global App
    App.configOpen := true
    App.configGui.Show("w780 h600")
}

HideConfig() {
    global App
    if IsObject(App.ActiveSlot)
        App.ActiveSlot.Cancel()
    App.configOpen := false
    App.configGui.Hide()
}

ShowAbout() {
    global App
    ShowConfig()
    App.tabCtl.Choose(7)
}

; ============================================================
; BUTTON MAPPING TABS
; ============================================================

CreateButtonTab(dev) {
    global App
    gui := App.configGui

    gui.AddText("x20 y44 w120 h18", dev.name " device ID:")
    dev.idEdit := gui.AddEdit("x125 y41 w45 h22 Number Limit2 Background303030 cFFFFFF", dev.id)
    dev.idEdit.OnEvent("LoseFocus", NormalizeUI)

    dev.zone := gui.AddText("x20 y72 w700 h34 Border Center +0x200 +0x100 Background303030", "")
    gui.AddText("x20 y112 w700 h18", "Hover over the box, press a controller button, then assign a keyboard key.")

    Loop App.MaxButtonRows {
        i := A_Index
        x := 20 + Mod(i - 1, 3) * 236
        y := 138 + ((i - 1) // 3) * 29

        row := {}
        row.label := gui.AddText("x" x " y" (y + 4) " w66 h18 Hidden", "")
        row.slot := KeySlot(gui, "x" (x + 68) " y" y " w82 h24 Hidden")
        row.live := gui.AddText("x" (x + 156) " y" (y + 4) " w14 h18 Hidden", "0")
        row.del := gui.AddButton("x" (x + 176) " y" y " w22 h24 Hidden", "x")
        row.del.OnEvent("Click", RemoveBinding.Bind(dev, i))
        dev.rows.Push(row)
    }
}

RenderRows(dev) {
    for i, row in dev.rows {
        show := (i <= dev.binds.Length)

        if show {
            row.label.Text := InputLabel(dev.binds[i].input)
            row.slot.target := dev.binds[i]
            row.slot.Refresh()
        } else {
            row.slot.target := ""
        }

        row.label.Visible := show
        row.slot.btn.Visible := show
        row.live.Visible := show
        row.del.Visible := show
    }
}

RemoveBinding(dev, i, *) {
    global App
    Critical "On"

    if (i > dev.binds.Length)
        return

    if IsObject(App.ActiveSlot)
        App.ActiveSlot.Cancel()

    SetHeld(dev.binds[i], false)
    dev.binds.RemoveAt(i)
    RenderRows(dev)
    SetTimer(SaveLastSession, -1500)
}

ScanBind() {
    global App
    idx := App.tabCtl.Value

    if (idx > 2)
        return

    dev := App.Devs[idx]
    full := (dev.binds.Length >= App.MaxButtonRows)

    MouseGetPos(, , , &hCtl, 2)
    over := (hCtl = dev.zone.Hwnd)

    if (A_TickCount < dev.flashUntil)
        txt := dev.flashText
    else if full
        txt := "List is full. Remove a row to add another input."
    else if over
        txt := "Listening... press a button or hat on the " dev.name
    else
        txt := "Hover here, then press a button or hat on the " dev.name

    SetText(dev.zone, txt)

    if (!over || full)
        return

    input := FindNewInput(dev)
    if (input != "") {
        dev.binds.Push(Binding(input, ""))
        RenderRows(dev)
        dev.flashText := "Added " InputLabel(input) " - now assign its key."
        dev.flashUntil := A_TickCount + 1500
        SetTimer(SaveLastSession, -1500)
    }
}

; ============================================================
; AXIS TAB - NORMAL AXIS MAPPING ONLY
; ============================================================

CreateAxisTab() {
    global App
    gui := App.configGui

    gui.AddText("x20 y40 w720 h20", "Configure normal joystick-to-keyboard axes here. Hinge settings are on the Hinge Control tab.")
    gui.AddText("x24 y66 w26 h18", "On")
    gui.AddText("x56 y66 w110 h18", "Axis name")
    gui.AddText("x170 y66 w44 h18", "Device")
    gui.AddText("x216 y66 w52 h18", "Input")
    gui.AddText("x274 y66 w84 h18", "Type")
    gui.AddText("x364 y66 w44 h18", "Dead %")
    gui.AddText("x410 y66 w96 h18", "Negative key")
    gui.AddText("x512 y66 w96 h18", "Positive key")
    gui.AddText("x616 y66 w60 h18", "Invert")

    for i, p in App.AxisProfiles {
        y := 88 + (i - 1) * 35
        r := {}

        r.on := gui.AddCheckbox("x26 y" (y + 2) " w20 h20", "")
        r.on.OnEvent("Click", AxisRowChanged.Bind(i))

        r.name := gui.AddEdit("x56 y" y " w112 h22 Limit24 Background303030 cFFFFFF", "")
        r.dev := gui.AddEdit("x174 y" y " w36 h22 Number Limit2 Background303030 cFFFFFF", "")
        r.axis := gui.AddDropDownList("x216 y" y " w52 Choose1", ["X", "Y", "Z", "R", "U", "V"])
        r.mode := gui.AddDropDownList("x274 y" y " w84 Choose1", ["Centered", "Unipolar"])
        r.dz := gui.AddEdit("x364 y" y " w40 h22 Number Limit2 Background303030 cFFFFFF", "")
        r.neg := KeySlot(gui, "x410 y" (y - 1) " w96 h24")
        r.pos := KeySlot(gui, "x512 y" (y - 1) " w96 h24")
        r.inv := gui.AddCheckbox("x616 y" (y + 2) " w60 h20", "Invert")

        for ctrl in [r.name, r.dev, r.dz]
            ctrl.OnEvent("LoseFocus", NormalizeUI)

        r.mode.OnEvent("Change", AxisRowChanged.Bind(i))
        p.row := r
    }

    App.axisCountText := gui.AddText("x20 y460 w400 h18", "")
}

AxisRowChanged(i, *) {
    global App
    UpdateAxisRowState(i)
    UpdateAxisCount()
}

UpdateAxisRowState(i) {
    global App
    r := App.AxisProfiles[i].row
    on := !!r.on.Value

    for ctrl in [r.name, r.dev, r.axis, r.mode, r.dz, r.inv, r.pos.btn]
        SetEnabled(ctrl, on)

    SetEnabled(r.neg.btn, on && (r.mode.Value = 1 || App.AxisProfiles[i].hingeMode))
}

UpdateAxisCount() {
    global App
    n := 0
    for p in App.AxisProfiles {
        if p.row.on.Value
            n++
    }
    App.axisCountText.Text := n " / " App.MaxAxes " axes enabled"
}

RedrawAxis(*) {
    global App
    for p in App.AxisProfiles {
        p.row.axis.Redraw()
        p.row.mode.Redraw()
    }
}

; ============================================================
; HINGE CONTROL TAB
; ============================================================

CreateHingeTab() {
    global App
    gui := App.configGui

    gui.SetFont("s9 Bold cFFFFFF", "Segoe UI")
    gui.AddText("x20 y40 w720 h20", "HINGE POSITION CONTROL")
    gui.SetFont("s8 Norm cFFFFFF", "Segoe UI")

    gui.AddText("x20 y64 w720 h42",
        "Enable Hinge Control for an axis if the block you want to control is a hinge. "
        "ACS estimates the hinge angle and adjusts key presses to move it towards the joystick position.")

    gui.AddText("x20 y108 w720 h30",
        "For best results, centre the hinge in-game before starting ACS. The displayed angle is an estimate, not a reading from Besiege.")

    gui.AddText("x24 y151 w25 h18", "On")
    gui.AddText("x55 y151 w105 h18", "Axis")
    gui.AddText("x164 y151 w55 h18", "Speed")
    gui.AddText("x226 y151 w105 h18", "Max − angle")
    gui.AddText("x340 y151 w105 h18", "Max + angle")
    gui.AddText("x454 y151 w100 h18", "Auto-return")
    gui.AddText("x560 y151 w90 h18", "Estimate")
    gui.AddText("x660 y151 w80 h18", "Reset")

    for i, p in App.AxisProfiles {
        y := 176 + (i - 1) * 29
        r := {}

        r.on := gui.AddCheckbox("x26 y" (y + 2) " w20 h20", "")
        r.name := gui.AddText("x55 y" (y + 3) " w105 h18", p.name)
        r.speed := gui.AddEdit("x164 y" y " w55 h22 Background303030 cFFFFFF", "1.00")
        r.negMax := gui.AddEdit("x226 y" y " w105 h22 Background303030 cFFFFFF", "45")
        r.posMax := gui.AddEdit("x340 y" y " w105 h22 Background303030 cFFFFFF", "45")
        r.auto := gui.AddCheckbox("x454 y" (y + 2) " w100 h20", "Return")
        r.estimate := gui.AddText("x560 y" (y + 3) " w90 h18", "0.0°")
        r.reset := gui.AddButton("x660 y" (y - 1) " w76 h24", "Reset")
        r.reset.OnEvent("Click", ResetHingeEstimate.Bind(i))

        for ctrl in [r.speed, r.negMax, r.posMax]
            ctrl.OnEvent("LoseFocus", NormalizeUI)

        r.on.OnEvent("Click", HingeRowChanged.Bind(i))
        r.auto.OnEvent("Click", HingeRowChanged.Bind(i))
        p.hingeRow := r
    }

    gui.AddButton("x20 y478 w180 h28", "Reset all estimates")
        .OnEvent("Click", ResetAllHingeEstimates)

    gui.AddText("x220 y478 w520 h42",
        "Speed 1.00 = 100°/second. Auto-return assumes the hinge returns at half the configured speed.")
}

HingeRowChanged(i, *) {
    global App
    ; Apply immediately (releases held keys), then refresh the controls.
    NormalizeUI()
    App.lastSig := UISignature()
}

; ============================================================
; PRESET / HELP / ABOUT TABS
; ============================================================

CreatePresetTab() {
    global App
    gui := App.configGui

    gui.AddText("x22 y44 w340 h18", "Saved presets (double-click to load)")
    gui.AddText("x22 y68 w55 h18", "Search:")
    App.presetSearch := gui.AddEdit("x80 y65 w282 h22 Background303030 cFFFFFF", "")
    App.presetSearch.OnEvent("Change", (*) => RefreshPresetList())

    App.presetList := gui.AddListBox("x22 y96 w340 h380 Background303030 cFFFFFF", [])
    App.presetList.OnEvent("Change", PresetPicked)
    App.presetList.OnEvent("DoubleClick", (*) => LoadPreset())

    gui.AddText("x392 y44 w330 h18", "Preset name:")
    App.presetName := gui.AddEdit("x392 y64 w330 h24 Background303030 cFFFFFF", "")

    gui.AddButton("x392 y100 w160 h30", "Save").OnEvent("Click", (*) => SavePreset())
    gui.AddButton("x562 y100 w160 h30", "Load selected").OnEvent("Click", (*) => LoadPreset())
    gui.AddButton("x392 y138 w160 h30", "Delete selected").OnEvent("Click", (*) => DeletePreset())
    gui.AddButton("x562 y138 w160 h30", "Open folder").OnEvent("Click", (*) => OpenPresetFolder())

    gui.AddText("x392 y190 w330 h90",
        "Save: type a name and press Save. Existing presets can be overwritten. "
        "Load or delete: select a preset first. Your last settings are also restored automatically.")

    App.presetStatus := gui.AddText("x392 y300 w330 h60", "")

    gui.AddText("x22 y495 w700 h18", "Virtual Stick display source:")
    gui.AddText("x22 y518 w60 h18", "Device")
    App.virtualDevice := gui.AddDropDownList("x82 y514 w65 Choose1", ["1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16"])
    App.virtualDevice.OnEvent("Change", (*) => SaveLastSession())

    gui.AddText("x165 y518 w55 h18", "X input")
    App.virtualX := gui.AddDropDownList("x220 y514 w65 Choose1", ["X", "Y", "Z", "R", "U", "V"])
    App.virtualX.OnEvent("Change", (*) => SaveLastSession())

    gui.AddText("x300 y518 w55 h18", "Y input")
    App.virtualY := gui.AddDropDownList("x355 y514 w65 Choose2", ["X", "Y", "Z", "R", "U", "V"])
    App.virtualY.OnEvent("Change", (*) => SaveLastSession())
}

CreateHelpTab() {
    global App
    gui := App.configGui

    gui.SetFont("s9 Bold cFFFFFF", "Segoe UI")
    gui.AddText("x24 y42 w350 h18", "Getting started")
    gui.AddText("x392 y42 w350 h18", "Troubleshooting")
    gui.SetFont("s9 Norm cFFFFFF", "Segoe UI")

    gui.AddText("x24 y62 w350 h430",
        "1. Connect your joystick, throttle and pedals before opening ACS.`n`n"
        "2. Open Axis. Enable a row, select its device and input, then assign the keyboard key used by your game.`n`n"
        "3. For controller buttons, open Stick Buttons or Throttle Buttons. Hover over the listening area and press a controller button.`n`n"
        "4. Open Hinge Control to enable position control for hinge axes. Set speed and the negative and positive angle limits separately.`n`n"
        "5. Centre the in-game hinge, press Reset for that axis, then press Start or F11.`n`n"
        "6. Press Stop or F12 to release all keys.")

    gui.AddText("x392 y62 w350 h430",
        "Wrong device: the wrong input moves, or nothing moves. Check the device number in joy.cpl.`n`n"
        "Wrong input letter: try X, Y, Z, R, U or V.`n`n"
        "Pedals working backwards: enable Invert on the Axis tab.`n`n"
        "Game ignores keys: try running ACS as administrator if the game is also running as administrator.`n`n"
        "Hinge estimate drifting: stop ACS, centre the hinge physically and press Reset estimate.`n`n"
        "The estimate cannot account for collisions, obstructions, game pauses or missed keyboard input. It is not the actual in-game angle.`n`n"
        "Fullscreen games: try borderless windowed mode if simulated keys are ignored.")
}

CreateAboutTab() {
    global App
    gui := App.configGui

    gui.SetFont("s16 Bold cFFFFFF", "Segoe UI")
    gui.AddText("x30 y50 w700 h30", App.FullName)

    gui.SetFont("s9 Norm cFFFFFF", "Segoe UI")
    gui.AddText("x30 y88 w700 h20", "Version " App.Version " | Made by " App.Author)

    gui.AddText("x30 y126 w680 h100",
        "ACS lets you play keyboard-only games using a joystick, throttle or pedals. "
        "Normal axes use pulse-density modulation. Hinge Control estimates hinge position "
        "and adjusts key presses to approach the target requested by the axis.")

    gui.AddText("x30 y250 w680 h100",
        "Hotkeys:`nF9 - show / hide Virtual Stick`nF10 - open configuration`nF11 - start`nF12 - stop")

    gui.AddText("x30 y380 w680 h50", "Settings and presets are saved in:`n" App.DataDir)
}

; ============================================================
; UI SYNCHRONISATION
; ============================================================

PushUI() {
    global App

    for dev in App.Devs {
        SetEdit(dev.idEdit, dev.id)
        RenderRows(dev)
    }

    for i, p in App.AxisProfiles {
        r := p.row
        r.on.Value := p.enabled ? 1 : 0
        SetEdit(r.name, p.name)
        SetEdit(r.dev, p.device)

        ai := Max(1, AxisIndex(p.axis))
        mi := (p.mode = "Centered") ? 1 : 2

        if (r.axis.Value != ai)
            r.axis.Choose(ai)
        if (r.mode.Value != mi)
            r.mode.Choose(mi)

        SetEdit(r.dz, p.deadzone)
        r.neg.target := p.neg
        r.neg.Refresh()
        r.pos.target := p.pos
        r.pos.Refresh()
        r.inv.Value := p.invert ? 1 : 0
        UpdateAxisRowState(i)

        h := p.hingeRow
        h.on.Value := p.hingeMode ? 1 : 0
        SetEdit(h.speed, Format("{:.2f}", p.hingeSpeed))
        SetEdit(h.negMax, Format("{:.1f}", p.hingeNegMax))
        SetEdit(h.posMax, Format("{:.1f}", p.hingePosMax))
        h.auto.Value := p.hingeAutoReturn ? 1 : 0
        h.name.Text := p.name
        SetText(h.estimate, Round(p.hingeAngle, 1) "°")

        SetEnabled(h.speed, p.hingeMode)
        SetEnabled(h.negMax, p.hingeMode)
        SetEnabled(h.posMax, p.hingeMode)
        SetEnabled(h.auto, p.hingeMode)
    }

    UpdateAxisCount()
    App.lastSig := UISignature()
}

UISignature() {
    global App
    s := ""

    for dev in App.Devs
        s .= dev.idEdit.Value . "|"

    for p in App.AxisProfiles {
        r := p.row
        h := p.hingeRow

        s .= r.on.Value . "," . r.name.Value . "," . r.dev.Value . ","
        s .= r.axis.Value . "," . r.mode.Value . ","
        s .= r.dz.Value . "," . r.inv.Value . ","
        s .= h.on.Value . "," . h.speed.Value . ","
        s .= h.negMax.Value . "," . h.posMax.Value . ","
        s .= h.auto.Value . ";"
    }

    s .= App.virtualDevice.Value . ","
        . App.virtualX.Value . ","
        . App.virtualY.Value

    return s
}

AutoApply() {
    global App
    sig := UISignature()
    if (sig = App.lastSig)
        return

    ApplyFromUI()
    App.lastSig := sig
}

NormalizeUI(*) {
    global App
    ApplyFromUI()
    PushUI()
}

ApplyFromUI() {
    global App
    Critical "On"
    ReleaseAll()

    for dev in App.Devs
        dev.id := Clamp(ReadInt(dev.idEdit.Value, dev.id), 1, 16)

    for i, p in App.AxisProfiles {
        r := p.row
        h := p.hingeRow

        p.enabled := !!r.on.Value
        nm := Trim(r.name.Value)
        p.name := (nm = "") ? "Axis " i : nm
        p.device := Clamp(ReadInt(r.dev.Value, p.device), 1, 16)
        p.axis := SubStr(App.AxisLetters, Max(1, r.axis.Value), 1)
        p.mode := (r.mode.Value = 2) ? "Unipolar" : "Centered"
        p.deadzone := Clamp(ReadInt(r.dz.Value, p.deadzone), 0, (p.mode = "Centered") ? 49 : 99)
        p.invert := !!r.inv.Value

        p.hingeMode := !!h.on.Value
        p.hingeSpeed := Clamp(ReadFloat(h.speed.Value, p.hingeSpeed), 0.01, 10.0)
        p.hingeNegMax := Clamp(ReadFloat(h.negMax.Value, p.hingeNegMax), 1.0, 180.0)
        p.hingePosMax := Clamp(ReadFloat(h.posMax.Value, p.hingePosMax), 1.0, 180.0)
        p.hingeAutoReturn := !!h.auto.Value

        p.smoothNeg := 0
        p.smoothPos := 0
        p.neg.strength := 0
        p.pos.strength := 0
        p.out := 0
        p.hingeTarget := Clamp(p.hingeTarget, -p.hingeNegMax, p.hingePosMax)
        p.hingeAngle := Clamp(p.hingeAngle, -p.hingeNegMax, p.hingePosMax)
        p.hingeLastTick := 0
    }

    ids := Map()
    for dev in App.Devs
        ids[dev.id] := true

    for p in App.AxisProfiles {
        if p.enabled
            ids[p.device] := true
    }

    ; The Virtual Stick source must be polled too.
    ids[Max(1, App.virtualDevice.Value)] := true

    App.PollIDs := []
    for id in ids
        App.PollIDs.Push(id)

    ResizeMonitor()
    SetTimer(SaveLastSession, -1500)
}

; ============================================================
; PRESETS AND SETTINGS
; ============================================================

PresetFolder() {
    global App
    return App.DataDir "\Presets"
}

SanitizePresetName(name) {
    name := RegExReplace(name, '[\\/:*?"<>|]', "_")
    return SubStr(Trim(name, " ."), 1, 60)
}

PresetPicked(*) {
    global App
    if (App.presetList.Text != "")
        App.presetName.Value := App.presetList.Text
}

RefreshPresetList() {
    global App
    keep := App.presetList.Text
    query := Trim(App.presetSearch.Value)
    names := ""

    if DirExist(PresetFolder()) {
        Loop Files, PresetFolder() "\*.ini" {
            nm := SubStr(A_LoopFileName, 1, -4)
            if (query = "" || InStr(nm, query)) {
                if (names != "")
                    names .= "`n"
                names .= nm
            }
        }
    }

    App.presetList.Delete()
    if (names = "")
        return

    App.presetList.Add(StrSplit(Sort(names), "`n"))
    if (keep != "")
        try App.presetList.Choose(keep)
}

SavePreset() {
    global App
    AutoApply()

    name := SanitizePresetName(Trim(App.presetName.Value))
    if (name = "")
        name := App.presetList.Text

    if (name = "") {
        App.presetStatus.Text := "Type a name first."
        return
    }

    file := PresetFolder() "\" name ".ini"

    if (FileExist(file) && MsgBox("Overwrite preset '" name "'?", "Overwrite preset", "YesNo Icon?") != "Yes")
        return

    try {
        if !DirExist(PresetFolder())
            DirCreate(PresetFolder())
        WriteSettings(file)
    } catch as e {
        App.presetStatus.Text := "Could not save: " e.Message
        return
    }

    App.presetName.Value := name
    RefreshPresetList()
    try App.presetList.Choose(name)
    App.presetStatus.Text := "Saved '" name "'."
}

LoadPreset() {
    global App
    name := App.presetList.Text

    if (name = "")
        name := SanitizePresetName(Trim(App.presetName.Value))

    if (name = "") {
        App.presetStatus.Text := "Select a preset first."
        return
    }

    file := PresetFolder() "\" name ".ini"
    if !FileExist(file) {
        App.presetStatus.Text := "Preset not found."
        return
    }

    ; Stop AutoApply from overwriting the new settings with the old UI.
    Critical "On"

    try {
        StopController()
        ReadSettings(file)
        PushUI()
        ApplyFromUI()
        PushUI()
    } catch as e {
        App.presetStatus.Text := "Could not load: " e.Message
        return
    }

    App.presetName.Value := name
    App.presetStatus.Text := "Loaded '" name "'."
}

DeletePreset() {
    global App
    name := App.presetList.Text

    if (name = "") {
        App.presetStatus.Text := "Select a preset first."
        return
    }

    file := PresetFolder() "\" name ".ini"
    if (FileExist(file) && MsgBox("Delete preset '" name "'?", "Delete preset", "YesNo Icon?") = "Yes") {
        FileDelete(file)
        if (App.presetName.Value = name)
            App.presetName.Value := ""
        RefreshPresetList()
        App.presetStatus.Text := "Deleted '" name "'."
    }
}

OpenPresetFolder() {
    if !DirExist(PresetFolder())
        DirCreate(PresetFolder())
    Run('explorer.exe "' PresetFolder() '"')
}

SaveLastSession() {
    global App
    try WriteSettings(App.SessionFile)
}

WriteSettings(file) {
    global App
    nl := "`r`n"
    t := "[Devices]" nl

    for dev in App.Devs
        t .= dev.iniId "=" dev.id nl

    for i, p in App.AxisProfiles {
        t .= nl "[Axis" i "]" nl
        t .= "Name=" p.name nl
        t .= "Device=" p.device nl
        t .= "Input=" p.axis nl
        t .= "Mode=" p.mode nl
        t .= "Deadzone=" p.deadzone nl
        t .= "NegativeKey=" p.neg.key nl
        t .= "PositiveKey=" p.pos.key nl
        t .= "Invert=" (p.invert ? 1 : 0) nl
        t .= "Enabled=" (p.enabled ? 1 : 0) nl
        t .= "HingeMode=" (p.hingeMode ? 1 : 0) nl
        t .= "HingeSpeed=" p.hingeSpeed nl
        t .= "HingeNegMax=" p.hingeNegMax nl
        t .= "HingePosMax=" p.hingePosMax nl
        t .= "HingeAutoReturn=" (p.hingeAutoReturn ? 1 : 0) nl
    }

    t .= nl "[VirtualStick]" nl
    t .= "Device=" App.virtualDevice.Value nl
    t .= "X=" App.virtualX.Value nl
    t .= "Y=" App.virtualY.Value nl

    for dev in App.Devs {
        t .= nl "[" dev.section "]" nl "Count=" dev.binds.Length nl
        for j, b in dev.binds
            t .= "Input" j "=" b.input nl "Key" j "=" b.key nl
    }

    f := FileOpen(file, "w", "UTF-16")
    f.Write(t)
    f.Close()
}

ReadSettings(file) {
    global App

    for dev in App.Devs
        dev.id := Clamp(ReadInt(IniRead(file, "Devices", dev.iniId, dev.id), dev.id), 1, 16)

    for i, p in App.AxisProfiles {
        sec := "Axis" i

        p.name := IniRead(file, sec, "Name", p.name)
        p.device := Clamp(ReadInt(IniRead(file, sec, "Device", p.device), p.device), 1, 16)

        axis := StrUpper(IniRead(file, sec, "Input", p.axis))
        if (StrLen(axis) = 1 && InStr(App.AxisLetters, axis))
            p.axis := axis

        p.mode := (IniRead(file, sec, "Mode", p.mode) = "Unipolar") ? "Unipolar" : "Centered"
        p.deadzone := ReadInt(IniRead(file, sec, "Deadzone", p.deadzone), p.deadzone)
        p.neg.key := Trim(IniRead(file, sec, "NegativeKey", p.neg.key))
        p.pos.key := Trim(IniRead(file, sec, "PositiveKey", p.pos.key))
        p.invert := (ReadInt(IniRead(file, sec, "Invert", p.invert ? 1 : 0), 0) != 0)
        p.enabled := (ReadInt(IniRead(file, sec, "Enabled", p.enabled ? 1 : 0), 0) != 0)

        p.hingeMode := (ReadInt(IniRead(file, sec, "HingeMode", 0), 0) != 0)
        p.hingeSpeed := Clamp(ReadFloat(IniRead(file, sec, "HingeSpeed", 1.0), 1.0), 0.01, 10.0)
        p.hingeAutoReturn := (ReadInt(IniRead(file, sec, "HingeAutoReturn", 1), 1) != 0)

        ; Older settings files had a single HingeMaxAngle for both sides.
        oldMax := IniRead(file, sec, "HingeMaxAngle", 45.0)
        p.hingeNegMax := Clamp(ReadFloat(IniRead(file, sec, "HingeNegMax", oldMax), 45.0), 1.0, 180.0)
        p.hingePosMax := Clamp(ReadFloat(IniRead(file, sec, "HingePosMax", oldMax), 45.0), 1.0, 180.0)

        p.hingeAngle := 0.0
        p.hingeTarget := 0.0
        p.hingeLastTick := 0
        p.hingePulseAccumulator := 0
    }

    App.virtualDevice.Choose(Clamp(ReadInt(IniRead(file, "VirtualStick", "Device", 1), 1), 1, 16))
    App.virtualX.Choose(Clamp(ReadInt(IniRead(file, "VirtualStick", "X", 1), 1), 1, 6))
    App.virtualY.Choose(Clamp(ReadInt(IniRead(file, "VirtualStick", "Y", 2), 2), 1, 6))

    for dev in App.Devs {
        dev.binds := []
        n := ReadInt(IniRead(file, dev.section, "Count", -1), -1)

        if (n >= 0) {
            Loop Min(n, App.MaxButtonRows) {
                input := IniRead(file, dev.section, "Input" A_Index, "")
                if ValidInput(input)
                    dev.binds.Push(Binding(input, Trim(IniRead(file, dev.section, "Key" A_Index, ""))))
            }
        } else {
            Loop 32 {
                k := Trim(IniRead(file, "Buttons", dev.legacyId ":" A_Index, ""))
                if (k != "")
                    dev.binds.Push(Binding(String(A_Index), k))
            }
        }
    }
}

; ============================================================
; CLEANUP
; ============================================================

CleanupController(*) {
    global App
    ReleaseAll()

    if App.periodActive {
        DllCall("winmm\timeEndPeriod", "UInt", 1)
        App.periodActive := false
    }

    SaveLastSession()
}
