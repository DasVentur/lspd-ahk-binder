; =====================================================================
;   timers.ahk — таймери з біндів (крок TIMER), стопкою поверх гри
; =====================================================================
; Крок бінда-дії:
;     TIMER 5:00 "Стимулятор"     ; 90 / 5:00 / 1:00:00
;     TIMER "Чекаю відповідь"     ; без часу — просто чекає
; Якщо TIMER останній у бінді — це звичайний таймер на екрані.
; Якщо після нього є ще кроки — вони ЧЕКАЮТЬ: на плашці підказки
;     F4 — далі · Shift+F4 — стоп
; "Далі" можна будь-коли (не обов'язково чекати нуля) — виконується решта
; кроків (там може бути наступний TIMER). "Стоп" — таймер прибирається,
; решта кроків не виконується. На нулі плашка мигає, поки не вибереш.
; Поки бінд чекає, інші бінди працюють як звичайно.
;
; Клавіша таймерів (settings.ini → [General] timer_hotkey; вкладка
; "Загальне"), далі — F4:
;   F4       — "поточна" плашка (на ній підказки): таймер на нулі — прибрати,
;              таймер з кроками — далі; якщо такої немає — меню;
;   Shift+F4 — один таймер: стоп; кілька: меню, де в кожного таймера свої
;              пункти (▶ далі / ✖ стоп) і живий час. Цифра — вибрати, Esc — закрити.
; Коли таймерів немає, клавіші не перехоплюються.
; Плашки — одна під одною (під плашкою набору, якщо він іде), лише коли
; GTA у фокусі; у записи OBS/скріни вони не потрапляють.
; =====================================================================

TIMERS_TRAY := "Скинути всі таймери"
TIMER_GAP := 6
TIMER_MENU_MAX := 10
TIMER_W := 320                 ; ширина плашки

; [{name, end (0 = без часу), done, rest (кроки, що чекають, або 0),
;   expand, extra, title, gui, ctrls, pos, h}]
timers := []
timersTick := false
timersBlink := false
timerKeysNow := []
timerMenu := Map("gui", 0, "items", [], "win", 0)

; "5:00" / "90" / "1:00:00" → секунди (0 — не розібрали)
ParseTimerDuration(s) {
    s := Trim(s)
    if RegExMatch(s, "^(\d+)$", &m)
        return Integer(m[1])
    if RegExMatch(s, "^(\d+):(\d{1,2})$", &m)
        return Integer(m[1]) * 60 + Integer(m[2])
    if RegExMatch(s, "^(\d+):(\d{1,2}):(\d{1,2})$", &m)
        return Integer(m[1]) * 3600 + Integer(m[2]) * 60 + Integer(m[3])
    return 0
}

FormatTimerDuration(secs) {
    secs := Max(0, secs)
    return (secs >= 3600) ? Format("{}:{:02}:{:02}", secs // 3600, Mod(secs, 3600) // 60, Mod(secs, 60))
                          : Format("{}:{:02}", secs // 60, Mod(secs, 60))
}

TimerLeft(t) => t.end ? Max(0, Ceil((t.end - A_TickCount) / 1000)) : 0
TimerHasRest(t) => IsObject(t.rest) && t.rest.Length > 0

; Крок TIMER. rest — кроки після нього (порожньо — звичайний таймер);
; expand/extra/title — як у RunStepList, щоб продовжити так само.
StartTimer(secs, name, rest := 0, expand := 0, extra := 0, title := "") {
    global timers
    hasRest := IsObject(rest) && rest.Length > 0
    if (secs <= 0 && !hasRest)
        return                                         ; таймер без часу і без кроків — нічого
    name := Trim(name) != "" ? Trim(name) : (Trim(title) != "" ? Trim(title) : "Таймер")
    item := { name: name, end: secs > 0 ? A_TickCount + secs * 1000 : 0, done: false
            , rest: hasRest ? rest : 0, expand: expand, extra: extra, title: title
            , endAt: secs > 0 ? DateAdd(A_Now, secs, "Seconds") : "", startedAt: A_Now
            , gui: 0, ctrls: 0, pos: "", h: 0 }
    TimerAdd(item)
}

; Додає таймер у стопку (той самий за назвою — заміняє на місці).
TimerAdd(item, save := true) {
    global timers
    replaced := false
    for i, t in timers {
        if (t.name = item.name) {                      ; той самий — перезапуск на місці
            TimerDestroy(t)
            timers[i] := item
            replaced := true
            break
        }
    }
    if !replaced
        timers.Push(item)
    if save
        SaveTimerState()
    TimersEnsureTick()
    TimersTickFn()
}

; ---------------------------------------------------------------------
;          ЗБЕРЕЖЕННЯ (settings.ini → [TimerState]) — на випадок
;          перезапуску біндера чи крашу
; ---------------------------------------------------------------------
; tI_name, tI_title, tI_end (дата-час кінця, порожньо — без часу),
; tI_started, tI_steps (скільки кроків чекає), tI_sJ (рядок кроку як у binds.txt).
; Кроки зберігаються лише для звичайних біндів (у наборів свої змінні).
SaveTimerState() {
    global timers
    pairs := "count=" timers.Length "`n"
    for i, t in timers {
        k := "t" i "_"
        pairs .= k "name=" t.name "`n" k "title=" t.title "`n" k "end=" t.endAt "`n" k "started=" t.startedAt "`n"
        rest := (TimerHasRest(t) && (!t.expand || t.expand = ExpandVars) && !t.extra) ? t.rest : []
        n := 0
        for st in rest
            if ((line := StepToLine(st)) != "")
                n++, pairs .= k "s" n "=" line "`n"
        pairs .= k "steps=" n "`n"
    }
    WriteStateSection("TimerState", pairs)
}

; При запуску біндера: повертає таймери, що були до перезапуску.
; Ті, що вже дійшли до нуля, з'являються одразу "на нулі". Старші за 12 год — ні.
RestoreTimerState() {
    n := SafeInt(ReadState("TimerState", "count", "0"), 0)
    restored := 0
    Loop n {
        k := "t" A_Index "_"
        name := ReadState("TimerState", k "name")
        started := ReadState("TimerState", k "started")
        endAt := ReadState("TimerState", k "end")
        if (name = "") || (started = "") || !IsTime(started)
            continue
        if (DateDiff(A_Now, started, "Hours") >= 12)
            continue
        rest := []
        Loop SafeInt(ReadState("TimerState", k "steps", "0"), 0)
            if (st := ParseStepLine(ReadState("TimerState", k "s" A_Index)))
                rest.Push(st)
        if (endAt = "" || !IsTime(endAt)) && !rest.Length
            continue
        left := (endAt != "" && IsTime(endAt)) ? DateDiff(endAt, A_Now, "Seconds") : 0
        item := { name: name, end: (endAt != "" && IsTime(endAt)) ? Max(1, A_TickCount + left * 1000) : 0, done: false
                , rest: rest.Length ? rest : 0, expand: 0, extra: 0, title: ReadState("TimerState", k "title")
                , endAt: endAt, startedAt: started, gui: 0, ctrls: 0, pos: "", h: 0 }
        TimerAdd(item, false)
        restored++
    }
    SaveTimerState()
    if restored
        TrayTip("Повернуто таймерів: " restored, "LSPD Binder — таймери")
}

RemoveTimer(t) {
    global timers
    for i, x in timers
        if (x = t) {
            TimerDestroy(x)
            timers.RemoveAt(i)
            break
        }
    SaveTimerState()
    TimersTickFn()
}

; "Далі": прибрати плашку і виконати решту кроків бінда.
ContinueTimer(t) {
    global bindBusy
    if !TimerHasRest(t) {
        RemoveTimer(t)
        return
    }
    if bindBusy {
        ToolTip("Зачекай - виконується інший бінд...")
        SetTimer(() => ToolTip(), -800)
        return
    }
    RemoveTimer(t)
    RunStepList(t.rest, t.expand ? t.expand : ExpandVars, t.extra, t.title)
}

ResetAllTimers(*) {
    global timers
    CloseTimerMenu()
    for t in timers
        TimerDestroy(t)
    timers := []
    SaveTimerState()
    TimersTickFn()
}

TimerDestroy(t) {
    if IsObject(t.gui)
        try t.gui.Destroy()
    t.gui := 0, t.pos := ""
}

; "Поточна" плашка — на неї діє F4 і на ній підказки: спершу звичайний
; таймер, що дійшов до нуля, потім таймер, після якого чекають кроки.
CurrentTimer() {
    global timers
    for t in timers
        if (t.done && !TimerHasRest(t))
            return t
    for t in timers
        if TimerHasRest(t)
            return t
    return 0
}

; ---------------------------------------------------------------------
;                          КЛАВІШІ ТАЙМЕРІВ
; ---------------------------------------------------------------------
TimerKeyCondition(*) {
    global timers
    return timers.Length > 0 && !GtaOnlyBlocks()
}

; Назва клавіші для підказок: "F4" або "Shift+F4" ("" — немає).
TimerKeyLabel(shift := false) {
    k := Trim(Cfg("General.timer_hotkey"))
    if (k = "")
        return ""
    return shift ? (InStr(k, "Shift+") ? "" : "Shift+" k) : k
}

ApplyTimerHotkey() {
    global timerKeysNow
    HotIf(TimerKeyCondition)
    for k in timerKeysNow
        try Hotkey(k, , "Off")
    timerKeysNow := []
    key := ResolveTriggerKey(Trim(Cfg("General.timer_hotkey")))
    if (key != "") {
        try {
            Hotkey(key, TimerKeyPressed, "On")
            timerKeysNow.Push(key)
            ; Shift + та сама клавіша — стоп / меню (якщо Shift ще не зайнятий)
            if RegExMatch(key, "^(~?)([\^!#+]*)(.+)$", &m) && !InStr(m[2], "+") {
                sk := m[1] "+" m[2] m[3]
                Hotkey(sk, TimerShiftKeyPressed, "On")
                timerKeysNow.Push(sk)
            }
        } catch as e {
            TrayTip("Клавіша таймерів [" key "] не розпізнана: " e.Message, "LSPD Binder")
        }
    }
    HotIf()
}

TimerKeyPressed(*) {
    if IsTimerMenuOpen() {
        CloseTimerMenu()
        return
    }
    t := CurrentTimer()
    if t
        ContinueTimer(t)                               ; звичайний на нулі — просто прибирається
    else
        OpenTimerMenu()
}

TimerShiftKeyPressed(*) {
    global timers
    if IsTimerMenuOpen()
        CloseTimerMenu()
    else if (timers.Length = 1)
        RemoveTimer(timers[1])                         ; стоп
    else
        OpenTimerMenu()
}

; ---------------------------------------------------------------------
;                              МЕНЮ
; ---------------------------------------------------------------------
IsTimerMenuOpen() {
    global timerMenu
    return IsObject(timerMenu["gui"])
}

#HotIf IsTimerMenuOpen()
*1::
*2::
*3::
*4::
*5::
*6::
*7::
*8::
*9::
*0::
*Numpad1::
*Numpad2::
*Numpad3::
*Numpad4::
*Numpad5::
*Numpad6::
*Numpad7::
*Numpad8::
*Numpad9::
*Numpad0::
{
    idx := Integer(RegExReplace(A_ThisHotkey, "\D"))
    RunTimerMenuItem(idx = 0 ? 10 : idx)
}
Esc:: CloseTimerMenu()
#HotIf

; Пункти: {act: "next"|"stop"|"all", t}
OpenTimerMenu() {
    global timers, timerMenu
    if !timers.Length
        return
    items := []
    room := TIMER_MENU_MAX - (timers.Length > 1 ? 1 : 0)
    for t in timers {
        need := TimerHasRest(t) ? 2 : 1
        if (items.Length + need > room)
            break
        if TimerHasRest(t)
            items.Push({ act: "next", t: t })
        items.Push({ act: "stop", t: t })
    }
    if (timers.Length > 1)
        items.Push({ act: "all", t: 0 })
    timerMenu["items"] := items
    timerMenu["win"] := WinExist("A")
    timerMenu["gui"] := ShowChoiceMenu(TimerMenuLabels(), 235, RunTimerMenuItem)
    SetTimer(TimerMenuWatchFocus, 100)
}

TimerMenuLabels() {
    global timerMenu
    labels := []
    for idx, it in timerMenu["items"] {
        n := "[" ((idx = 10) ? 0 : idx) "] | "
        t := it.t
        left := !IsObject(t) ? "" : !t.end ? "" : t.done ? "  (час вийшов)" : "  (" FormatTimerDuration(TimerLeft(t)) ")"
        switch it.act {
            case "all":  labels.Push(n "✖ Прибрати всі")
            case "next": labels.Push(n "▶ Далі — " t.name left)
            case "stop": labels.Push(n "✖ " (TimerHasRest(t) ? "Стоп" : "Прибрати") " — " t.name (TimerHasRest(t) ? "" : left))
        }
    }
    return labels
}

; Оновлює час у рядках відкритого меню (кличеться з таймера плашок).
TimerMenuRefresh() {
    global timerMenu
    if !IsTimerMenuOpen()
        return
    labels := TimerMenuLabels()
    i := 0
    for ctl in timerMenu["gui"] {
        if (ctl.Type != "Text" || !InStr(ctl.Value, "|"))
            continue                                   ; заголовок меню
        i++
        if (i <= labels.Length && ctl.Value != "  " labels[i])
            ctl.Value := "  " labels[i]
    }
}

CloseTimerMenu() {
    global timerMenu
    SetTimer(TimerMenuWatchFocus, 0)
    if IsObject(timerMenu["gui"]) {
        try timerMenu["gui"].Destroy()
        timerMenu["gui"] := 0
    }
}

TimerMenuWatchFocus() {
    global timerMenu
    if !IsTimerMenuOpen() || (WinExist("A") != timerMenu["win"])
        CloseTimerMenu()
}

RunTimerMenuItem(idx) {
    global timerMenu, timers
    if !IsTimerMenuOpen() || (idx > timerMenu["items"].Length)
        return
    it := timerMenu["items"][idx]
    CloseTimerMenu()
    if (it.act = "all") {
        ResetAllTimers()
        return
    }
    alive := false
    for x in timers
        if (x = it.t)
            alive := true
    if !alive                                          ; встиг зникнути
        return
    if (it.act = "next")
        ContinueTimer(it.t)
    else
        RemoveTimer(it.t)
}

; ---------------------------------------------------------------------
;                             ПЛАШКИ
; ---------------------------------------------------------------------
;   Виклик адвоката                    4:12
;   F4 — далі · Shift+F4 — стоп            ← лише на "поточній" плашці
TimersEnsureTick() {
    global timersTick
    if !timersTick {
        SetTimer(TimersTickFn, 250)
        timersTick := true
    }
}

TimersTickFn() {
    global timers, timersTick, timersBlink
    if !timers.Length {
        SetTimer(TimersTickFn, 0)
        timersTick := false
        CloseTimerMenu()
        return
    }
    inGame := WinActive("ahk_exe GTA5.exe")
    timersBlink := !timersBlink
    key := TimerKeyLabel(), sKey := TimerKeyLabel(true)
    cur := CurrentTimer()
    for t in timers {
        left := TimerLeft(t)
        if (t.end && left <= 0 && !t.done) {
            t.done := true
            if CfgBool("General.timer_sound")
                SetTimer(() => (SoundBeep(1000, 110), SoundBeep(1300, 140)), -1)
        }
        if !inGame {
            if IsObject(t.gui)
                try t.gui.Hide()
            continue
        }
        if !IsObject(t.gui)
            TimerCreateGui(t)
        c := t.ctrls

        ; час праворуч у першому рядку
        SetIfChanged(c["time"], t.end ? FormatTimerDuration(left) : "")
        SetColorIfChanged(c["time"], t.done ? (timersBlink ? "FFD24A" : "FF6A50") : (t.end && left <= 10) ? "FFD24A" : "E6E6E6")

        ; підказки — лише на поточній плашці
        hint := ""
        if (t = cur && key != "") {
            if TimerHasRest(t)
                hint := key " — далі" (sKey != "" ? " · " sKey " — " (timers.Length > 1 ? "меню" : "стоп") : "")
            else
                hint := key " — прибрати"
        }
        SetIfChanged(c["hint"], hint)
        SetColorIfChanged(c["hint"], (t.done && timersBlink) ? "FFD24A" : "7CE38B")
        TimerSetHeight(t, hint != "")
    }
    if inGame
        TimersLayout()
    TimerMenuRefresh()
}

TimerCreateGui(t) {
    g := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale +E0x20 +E0x08000000")   ; клік крізь, без фокусу
    g.BackColor := "101010"
    c := Map()
    g.SetFont("s11 Bold cE6E6E6", "Segoe UI")
    c["name"] := g.Add("Text", "x12 y7 w" (TIMER_W - 100) " h22 +0x200", t.name)
    c["time"] := g.Add("Text", "x" (TIMER_W - 92) " y7 w80 h22 Right +0x200", "")
    g.SetFont("s9 Bold c7CE38B", "Segoe UI")
    c["hint"] := g.Add("Text", "x12 y29 w" (TIMER_W - 24) " h18 +0x200", "")
    SetColorIfChanged(c["time"], "E6E6E6")     ; синхронізуємо кеш кольорів (hwnd міг бути в ужитку)
    SetColorIfChanged(c["hint"], "7CE38B")
    t.gui := g, t.ctrls := c, t.pos := "", t.h := 0
    g.Show("Hide w" TIMER_W " h36")
    WinSetTransparent(220, g)
    try DllCall("SetWindowDisplayAffinity", "Ptr", g.Hwnd, "UInt", 0x11)   ; не потрапляти в OBS/скріни
}

; Висота: 36 — один рядок, 52 — з підказками.
TimerSetHeight(t, withHint) {
    h := withHint ? 52 : 36
    if (t.h != h) {
        t.h := h
        t.ctrls["hint"].Visible := withHint
        t.gui.Move(, , TIMER_W, h)
        t.pos := ""                                    ; перерахувати стопку
    }
}

; Стопка зверху вниз у порядку запуску: під плашкою набору (якщо вона
; зараз на екрані), інакше з її місця; або з timer_x/timer_y, якщо задано.
TimersLayout() {
    global timers, recruit
    cx := Trim(Cfg("General.timer_x")), cy := Trim(Cfg("General.timer_y"))
    rg := (IsSet(recruit) && IsObject(recruit)) ? recruit["gui"] : 0
    if (cx != "" || cy != "") {
        x0 := SafeInt(cx, -1), y := SafeInt(cy, Round(A_ScreenHeight * 0.30))
    } else if IsObject(rg) && DllCall("IsWindowVisible", "Ptr", rg.Hwnd) {
        rg.GetPos(&rx, &ry, &rw, &rh)
        x0 := rx + rw, y := ry + rh + TIMER_GAP        ; праві краї вирівняні
    } else {
        x0 := -1, y := Round(A_ScreenHeight * 0.30)
    }
    for t in timers {
        if !IsObject(t.gui)
            continue
        h := t.h ? t.h : 36
        x := (x0 < 0) ? A_ScreenWidth - TIMER_W - 20 : (cx != "" ? x0 : x0 - TIMER_W)
        pos := x "," y
        if (t.pos != pos) {
            t.gui.Move(x, y)
            t.pos := pos
        }
        if !DllCall("IsWindowVisible", "Ptr", t.gui.Hwnd)
            t.gui.Show("NA")
        y += h + TIMER_GAP
    }
}

; ---------------------------------------------------------------------
;        ТИХИЙ ЗВУК, ПОКИ GTA НЕ У ФОКУСІ (settings.ini → bg_sound)
; ---------------------------------------------------------------------
; Таймер дійшов до нуля або настав час етапу набору, а ти в Alt+Tab —
; кожні BG_ALERT_EVERY мс грає тихий системний звук. Повернувся в GTA —
; звук припиняється (у самій грі все видно на плашках).
BG_ALERT_EVERY := 6000

BgAlertTick() {
    static lastAt := 0, wasPlaying := false
    if !CfgBool("General.bg_sound") || WinActive("ahk_exe GTA5.exe") || !BgAlertNeeded() {
        if wasPlaying {
            try SoundPlay(A_Temp "\__lspd_no_sound__.wav")    ; неіснуючий файл — зупиняє звук
            wasPlaying := false
        }
        lastAt := 0
        return
    }
    if (A_TickCount - lastAt >= BG_ALERT_EVERY) {
        lastAt := A_TickCount
        wasPlaying := true
        BgAlertPlay()
    }
}

; Чи є на що звернути увагу: таймер на нулі або настав час етапу набору.
BgAlertNeeded() {
    global timers, recruit
    for t in timers
        if t.end && TimerLeft(t) <= 0
            return true
    try {
        if recruit["active"] && recruit["cur"]
            && DateDiff(recruit["stages"][recruit["cur"]].time, A_Now, "Seconds") <= 0
            return true
    }
    return false
}

BgAlertPlay() {
    static file := ""
    if (file = "") {
        file := "*64"
        for f in ["Windows Notify System Generic.wav", "Windows Notify.wav", "notify.wav"]
            if FileExist(A_WinDir "\Media\" f) {
                file := A_WinDir "\Media\" f
                break
            }
    }
    try SoundPlay(file)
}
