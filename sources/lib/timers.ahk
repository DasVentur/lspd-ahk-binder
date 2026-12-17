; =====================================================================
;   timers.ahk — таймери з біндів (крок TIMER), стопкою поверх гри
; =====================================================================
; У будь-якому бінді-дії можна додати крок:
;     TIMER 5:00 "Стимулятор"      ; хв:сек
;     TIMER 90 "Адреналін"         ; секунди
;     TIMER 1:00:00 "Арешт"        ; год:хв:сек
; Натиснув бінд — праворуч з'являється плашка в стилі плашки набору:
;     Стимулятор
;     4:59
; Кілька таймерів стають одна під одною — під плашкою набору (якщо набір
; іде) або з того самого місця. Той самий таймер (та сама назва) ще раз —
; перезапускається з початку.
;
; Одна клавіша таймерів (settings.ini → [General] timer_hotkey, F11,
; міняється у вкладці "Загальне"):
;   • якийсь таймер дійшов до нуля (плашка мигає) → прибрати такі таймери;
;   • інакше, якщо таймери йдуть → меню: [1] Стимулятор — 4:12 ...
;     (час оновлюється наживо), цифра — прибрати цей таймер, Esc — закрити;
;   • таймерів немає → клавіша не перехоплюється, працює як звичайно.
; Плашки видно лише коли GTA у фокусі; у записи OBS/скріни вони не потрапляють.
; =====================================================================

TIMERS_TRAY := "Скинути всі таймери"
TIMER_GAP := 6

timers := []                 ; [{name, end, total, gui, ctrls, done, pos}]
timersTick := false
timersBlink := false
timerKeyNow := ""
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

TimerLeft(t) => Max(0, Ceil((t.end - A_TickCount) / 1000))

; Крок TIMER з бінда.
StartTimer(secs, name) {
    global timers
    name := Trim(name) != "" ? Trim(name) : "Таймер"
    if (secs <= 0)
        return
    for t in timers {
        if (t.name = name) {                  ; той самий — перезапуск
            t.end := A_TickCount + secs * 1000, t.total := secs, t.done := false
            TimersEnsureTick()
            TimersTickFn()
            return
        }
    }
    timers.Push({ name: name, end: A_TickCount + secs * 1000, total: secs, gui: 0, ctrls: 0, done: false, pos: "" })
    TimersEnsureTick()
    TimersTickFn()
}

RemoveTimer(t) {
    global timers
    for i, x in timers
        if (x = t) {
            TimerDestroy(x)
            timers.RemoveAt(i)
            break
        }
    TimersTickFn()
}

; Прибрати таймери, що дійшли до нуля.
AckTimers() {
    global timers
    keep := []
    for t in timers {
        if t.done
            TimerDestroy(t)
        else
            keep.Push(t)
    }
    timers := keep
    TimersTickFn()
}

ResetAllTimers(*) {
    global timers
    CloseTimerMenu()
    for t in timers
        TimerDestroy(t)
    timers := []
    TimersTickFn()
}

TimerDestroy(t) {
    if IsObject(t.gui)
        try t.gui.Destroy()
    t.gui := 0, t.pos := ""
}

TimersAnyDone() {
    global timers
    for t in timers
        if t.done
            return true
    return false
}

; ---------------------------------------------------------------------
;                          КЛАВІША ТАЙМЕРІВ
; ---------------------------------------------------------------------
TimerKeyCondition(*) {
    global timers
    return timers.Length > 0
}

ApplyTimerHotkey() {
    global timerKeyNow
    HotIf(TimerKeyCondition)
    if (timerKeyNow != "")
        try Hotkey(timerKeyNow, TimerKeyPressed, "Off")
    timerKeyNow := ""
    key := ResolveTriggerKey(Trim(Cfg("General.timer_hotkey")))
    if (key != "") {
        try {
            Hotkey(key, TimerKeyPressed, "On")
            timerKeyNow := key
        } catch as e {
            TrayTip("Клавіша таймерів [" key "] не розпізнана: " e.Message, "LSPD Binder")
        }
    }
    HotIf()
}

TimerKeyPressed(*) {
    if IsTimerMenuOpen()
        CloseTimerMenu()
    else if TimersAnyDone()
        AckTimers()
    else
        OpenTimerMenu()
}

; ---------------------------------------------------------------------
;                 МЕНЮ "ЯКИЙ ТАЙМЕР ПРИБРАТИ"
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

OpenTimerMenu() {
    global timers, timerMenu
    if !timers.Length
        return
    items := []
    for t in timers {
        if (items.Length = 9)
            break
        items.Push(t)
    }
    if (timers.Length > 1)
        items.Push("all")                              ; останній пункт — прибрати всі
    timerMenu["items"] := items
    timerMenu["win"] := WinExist("A")
    timerMenu["gui"] := ShowChoiceMenu(TimerMenuLabels(), 235, RunTimerMenuItem)
    SetTimer(TimerMenuWatchFocus, 100)
}

TimerMenuLabels() {
    global timerMenu
    labels := []
    for idx, it in timerMenu["items"] {
        n := (idx = 10) ? 0 : idx
        if !IsObject(it)
            labels.Push("[" n "] | ✖ Прибрати всі таймери")
        else
            labels.Push("[" n "] | " it.name " — " (it.done ? "готово" : FormatTimerDuration(TimerLeft(it))))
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
    global timerMenu
    if !IsTimerMenuOpen() || (idx > timerMenu["items"].Length)
        return
    it := timerMenu["items"][idx]
    CloseTimerMenu()
    if !IsObject(it)                                   ; "all"
        ResetAllTimers()
    else
        RemoveTimer(it)
}

; ---------------------------------------------------------------------
;                             ПЛАШКИ
; ---------------------------------------------------------------------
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
    key := Trim(Cfg("General.timer_hotkey"))
    for t in timers {
        left := TimerLeft(t)
        if (left <= 0 && !t.done) {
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
        if t.done {
            SetIfChanged(c["l2"], key != "" ? key " — прибрати" : "час вийшов")
            SetColorIfChanged(c["l2"], timersBlink ? "FFD24A" : "FF7A5A")
        } else {
            SetIfChanged(c["l2"], FormatTimerDuration(left))
            SetColorIfChanged(c["l2"], left <= 10 ? "FFD24A" : "9A9A9A")
        }
    }
    if inGame
        TimersLayout()
    TimerMenuRefresh()
}

; Плашка — як у набору: назва жирним, під нею відлік.
TimerCreateGui(t) {
    g := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x20 +E0x08000000")   ; клік крізь, без фокусу
    g.BackColor := "101010"
    g.MarginX := 12, g.MarginY := 7
    c := Map()
    g.SetFont("s11 Bold cE6E6E6", "Segoe UI")
    c["l1"] := g.Add("Text", "w300", t.name)
    g.SetFont("s11 Bold c9A9A9A", "Segoe UI")
    c["l2"] := g.Add("Text", "w300 y+1", "")
    SetColorIfChanged(c["l2"], "9A9A9A")       ; синхронізуємо кеш кольорів (hwnd міг бути в ужитку)
    t.gui := g, t.ctrls := c, t.pos := ""
    g.Show("Hide AutoSize")
    WinSetTransparent(215, g)
    try DllCall("SetWindowDisplayAffinity", "Ptr", g.Hwnd, "UInt", 0x11)   ; не потрапляти в OBS/скріни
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
        t.gui.GetPos(, , &w, &h)
        x := (x0 < 0) ? A_ScreenWidth - w - 20 : (cx != "" ? x0 : x0 - w)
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
