; =====================================================================
;   armor.ahk — підсвічування слабкого бронежилета (Quant RP, 1920x1080)
; =====================================================================
; Над мінімапою два рядки: ліворуч HP, праворуч бронежилет. Рядок — це
; смуга: чорна частина = скільки лишилось, сіра = скільки бракує. Біндер
; міряє довжину чорної частини (цифри не розпізнає — так надійніше).
;
; Працює лише НА ЗМІНІ (див. IsOnShift у bodycam.ahk: сповіщення "Ти розпочав
; робочу зміну!" або видна плашка BODYCAM). Не вдягнутий бронік (рядок 0,
; весь сірий) — теж підсвічується; коли не треба — вимикається клавішею.
;
; Коли рядки видно і бронік нижче порогу (80) — навколо правого рядка
; з'являється рамка, без звуку:
;   • іде КД на вдягання (знизу по центру іконка жилета з таймером)
;     → рамка горить рівно, тьмяно-помаранчева (вдягнути ще не можна);
;   • КД щойно скінчилось → перші ~2 с рамка мигає сильно й швидко,
;     далі за ~3 с плавно переходить у звичайне мигання;
;   • КД немає → звичайне плавне мигання.
; Іконок КД унизу може бути кілька, і жилет може сунутись вліво/вправо —
; біндер шукає його по всьому нижньому ряду.
;
; Екран читається 4 рази на секунду і лише коли GTA у фокусі.
; Вмикається/вимикається: вкладка "Загальне", пункт у треї, своя гаряча
; клавіша в грі (armor_hotkey) або settings.ini → [General] armor_watch;
; поріг — armor_min.
; =====================================================================

ARMOR_TRAY := "Підсвічувати слабкий бронік"

; Геометрія інтерфейсу Quant RP для 1920x1080
ARMOR_BAR    := { x1: 166, x2: 298, yTop: 861, yBot: 873, yCheck: 871, yText: 867 }   ; рядок броніка (правий)
; yTop — верхній ряд пікселів смуги: цифри його не зачіпають, по ньому й міряємо.
; yCheck — нижній ряд для перевірки, що це справді смуга; yText — ряд через цифри.
ARMOR_HP_BAR := { x1: 29,  x2: 162 }                                     ; рядок HP (лівий) — для перевірки
ARMOR_CD     := { x1: 480, x2: 1440, y1: 1004, y2: 1044 }                ; ряд іконок КД унизу по центру

armor := Map("on", false, "timer", 0, "gui", 0, "alpha", -1, "color", "", "suspend", false
           , "mode", "", "value", -1, "barMiss", 0, "lowStreak", 0, "lowV", -1
           , "cd", false, "cdMiss", 0, "cdEndAt", -100000
           , "lastSample", 0, "lastFrame", 0, "phaseStd", 0.0, "phaseStrong", 0.0
           , "grab", 0)

InitArmorWatch() {
    SetArmorWatch(CfgBool("General.armor_watch"), false)
    ApplyArmorHotkey()
}

; Гаряча клавіша вкл/викл — працює лише коли GTA у фокусі.
ArmorHotkeyCondition(*) => WinActive("ahk_exe GTA5.exe")

ApplyArmorHotkey() {
    static cur := ""
    HotIf(ArmorHotkeyCondition)
    if (cur != "")
        try Hotkey(cur, ArmorHotkeyPressed, "Off")
    cur := ""
    key := ResolveTriggerKey(Trim(Cfg("General.armor_hotkey")))
    if (key != "") {
        try {
            Hotkey(key, ArmorHotkeyPressed, "On")
            cur := key
        } catch as e {
            TrayTip("Клавіша броніка [" key "] не розпізнана: " e.Message, "LSPD Binder")
        }
    }
    HotIf()
}

ArmorHotkeyPressed(*) {
    global armor
    ToggleArmorWatch()
    ArmorToast(!armor["on"] ? "🦺 Бронік: не стежу"
             : "🦺 Бронік: стежу (поріг " ArmorThreshold() ")" (IsOnShift() ? "" : " — коли почнеш зміну"))
}

; Коротке повідомлення над рядками HP/броніка (в грі трей не видно).
ArmorToast(text) {
    static g := 0, lbl := 0
    if !IsObject(g) {
        g := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale +E0x20 +E0x08000000")
        g.BackColor := "101010"
        g.MarginX := 10, g.MarginY := 5
        g.SetFont("s10 Bold cE6E6E6", "Segoe UI")
        lbl := g.Add("Text", "w260", "")
        WinSetTransparent(225, g)
        ArmorExcludeFromCapture(g)
    }
    lbl.Value := text
    g.Show("NA x" ARMOR_HP_BAR.x1 " y" (ARMOR_BAR.yTop - 40) " AutoSize")
    SetTimer(() => g.Hide(), -1800)
}

; Вмикає/вимикає відслідковування. save=true — запам'ятати в settings.ini.
SetArmorWatch(on, save := true) {
    global armor
    on := on ? 1 : 0
    armor["on"] := on
    try (on ? A_TrayMenu.Check(ARMOR_TRAY) : A_TrayMenu.Uncheck(ARMOR_TRAY))
    if on
        ArmorSetTimer(200)
    else {
        ArmorSetTimer(0)
        ArmorReset()
    }
    UpdateShiftTimers()          ; броніку потрібен детект зміни
    if save
        SetCfg("General.armor_watch", on)
    SyncMainWindowCheck("armor", on)
}

ToggleArmorWatch(*) {
    global armor
    SetArmorWatch(!armor["on"])
}

; Після ручної правки settings.ini.
SyncArmorFromSettings() {
    global armor
    want := CfgBool("General.armor_watch")
    if (want != armor["on"])
        SetArmorWatch(want, false)
    ApplyArmorHotkey()
}

ArmorThreshold() => Max(1, Min(100, SafeInt(Cfg("General.armor_min"), 80)))

ArmorSetTimer(period) {
    global armor
    if (armor["timer"] = period)
        return
    armor["timer"] := period
    SetTimer(ArmorTick, period)
}

ArmorReset() {
    global armor
    armor["mode"] := "", armor["value"] := -1, armor["barMiss"] := 0, armor["lowStreak"] := 0
    armor["cd"] := false, armor["cdMiss"] := 0
    ArmorFrameShow(false)
}

; Сховати рамку на час скріна (набір робить скрін через CAPTUREBLT).
ArmorSuspend(on) {
    global armor
    armor["suspend"] := on
    if on
        ArmorFrameShow(false)
}

; ---------------------------------------------------------------------
;                        ЧИТАННЯ ЕКРАНА
; ---------------------------------------------------------------------
; Знімок прямокутника екрана в пам'ять (BitBlt без CAPTUREBLT — тож наші
; власні напівпрозорі вікна, як-от рамка, у знімок не потрапляють).
class ScreenGrab {
    __New(x, y, w, h) {
        this.x := x, this.y := y, this.w := w, this.h := h
        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0), NumPut("Int", w, bi, 4), NumPut("Int", -h, bi, 8)
        NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
        this.mdc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        this.hbm := DllCall("CreateDIBSection", "Ptr", this.mdc, "Ptr", bi, "UInt", 0, "Ptr*", &bits := 0, "Ptr", 0, "UInt", 0, "Ptr")
        this.bits := bits
        this.old := DllCall("SelectObject", "Ptr", this.mdc, "Ptr", this.hbm, "Ptr")
    }
    Grab() {
        sdc := DllCall("GetDC", "Ptr", 0, "Ptr")
        ok := DllCall("BitBlt", "Ptr", this.mdc, "Int", 0, "Int", 0, "Int", this.w, "Int", this.h
                    , "Ptr", sdc, "Int", this.x, "Int", this.y, "UInt", 0x00CC0020)
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", sdc)
        return ok
    }
    ; колір пікселя за екранними координатами → 0xRRGGBB
    Px(x, y) => NumGet(this.bits, ((y - this.y) * this.w + (x - this.x)) * 4, "UInt") & 0xFFFFFF
    __Delete() {
        DllCall("SelectObject", "Ptr", this.mdc, "Ptr", this.old)
        DllCall("DeleteObject", "Ptr", this.hbm)
        DllCall("DeleteDC", "Ptr", this.mdc)
    }
}

PxMax(c) => Max((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
PxMin(c) => Min((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF)
; Кольори смуги в нашому редуксі суцільні: заповнена частина чиста чорна (000000),
; порожня — рівний сірий 4B4B4B. Інші відтінки (меню, затемнення, анімація
; появи HUD) не рахуються — так рамка не спалахує, коли мінімапу сховано.
PxFill(c) => PxMax(c) <= 20                                          ; чорна (заповнена) частина
PxEmpty(c) => PxMin(c) >= 0x3C && PxMax(c) <= 0x5A && PxMax(c) - PxMin(c) <= 14   ; сіра (порожня)

; Довжина чорної частини рядка (у пікселях) на рядку y, або -1, якщо це не схоже на смугу.
; Поверх рядка можуть бути іконки (напр. помаранчеві "люди" біля мінімапи):
; такі пікселі не рахуються ні чорними, ні сірими. Якщо іконка закриває межу
; чорне/сіре, перекриті пікселі вважаються чорними — тобто бронік скоріше
; "більший", ніж менший, і зайвої тривоги не буде.
ArmorBarFill(g, x1, x2, y) {
    w := x2 - x1 + 1, firstEmpty := 0, other := 0
    Loop w {
        c := g.Px(x1 + A_Index - 1, y)
        if PxFill(c) {
            if firstEmpty                     ; чорне після сірого — це не смуга
                return -1
        } else if PxEmpty(c) {
            if !firstEmpty
                firstEmpty := A_Index
        } else
            other++
    }
    if (other > w * 0.35)                     ; більше третини закрито — не віримо
        return -1
    return firstEmpty ? firstEmpty - 1 : w
}

; Відсоток броніка (0..100) або -1, якщо рядків зараз не видно чи не розібрати.
; Не розібрали — нічого не підсвічуємо (краще пропустити, ніж смикати даремно).
ArmorReadBar(g) {
    b := ARMOR_BAR, hp := ARMOR_HP_BAR
    ; рядок HP має бути на місці (смуга + білі цифри), інакше HUD сховано
    if (ArmorBarFill(g, hp.x1, hp.x2, b.yTop) < 0 && ArmorBarFill(g, hp.x1, hp.x2, b.yCheck) < 0)
        || (ArmorWhiteCount(g, hp.x1 + 24, hp.x2 - 24, b.yText) < 2)
        return -1
    ; у рядку броніка теж мають бути білі цифри (навіть без броніка там "0")
    if ArmorWhiteCount(g, b.x1 + 24, b.x2 - 24, b.yText) < 2
        return -1
    ; міряємо по верхньому ряду; нижній — лише перевірка, що це смуга
    top := ArmorBarFill(g, b.x1, b.x2, b.yTop)
    if (top < 0) || (ArmorBarFill(g, b.x1, b.x2, b.yCheck) < 0)
        return -1
    return Round(top / (b.x2 - b.x1 + 1) * 100)
}

ArmorWhiteCount(g, x1, x2, y) {
    n := 0, x := x1
    while (x <= x2) {
        if PxMin(g.Px(x, y)) > 170
            n++
        x++
    }
    return n
}

; Іконка КД броніка: темне коло, всередині світлий жилет з двома лямками
; і темними смужками. Повертає x центру або 0.
ArmorFindCd(g) {
    c := ARMOR_CD
    x := c.x1 + 22
    while (x <= c.x2 - 22) {
        if PxMin(g.Px(x, 1027)) > 120 && PxMax(g.Px(x - 12, 1024)) < 80
                && PxMax(g.Px(x + 12, 1024)) < 80 && PxMax(g.Px(x, 1010)) < 80
                && ArmorVestAt(g, x)
            return x
        x++
    }
    return 0
}

ArmorVestAt(g, cx) {
    static light := [[-5, 1016], [4, 1016], [-6, 1020], [0, 1020], [5, 1020], [-8, 1027], [0, 1027], [8, 1027], [0, 1034], [-8, 1033], [7, 1033]]
    static dark  := [[-12, 1024], [12, 1024], [0, 1010], [0, 1038], [-14, 1032], [14, 1032]]
    static mid   := [[[-1, 1016], [0, 1016]], [[0, 1024], [-2, 1024]], [[0, 1031], [-2, 1031]]]   ; шийка й смужки
    total := light.Length + dark.Length + mid.Length, ok := 0
    for p in light
        ok += PxMin(g.Px(cx + p[1], p[2])) > 120
    for p in dark
        ok += PxMax(g.Px(cx + p[1], p[2])) < 80
    for pair in mid
        ok += (PxMax(g.Px(cx + pair[1][1], pair[1][2])) < 110 || PxMax(g.Px(cx + pair[2][1], pair[2][2])) < 110)
    return ok >= total - 2
}

; ---------------------------------------------------------------------
;                       ТАЙМЕР І СТАН
; ---------------------------------------------------------------------
ArmorTick() {
    global armor
    if !armor["on"]
        return
    if (A_ScreenWidth != 1920 || A_ScreenHeight != 1080) || !WinActive("ahk_exe GTA5.exe") || !IsOnShift() {
        if (armor["mode"] != "" || armor["cd"])
            ArmorReset()
        ArmorSetTimer(500)
        return
    }
    now := A_TickCount
    if (now - armor["lastSample"] >= 240) {
        armor["lastSample"] := now
        ArmorSample(now)
    }
    if (armor["mode"] = "") {
        ArmorFrameShow(false)
        ArmorSetTimer(200)
    } else {
        ArmorRender(now)
        ArmorSetTimer(40)
    }
}

ArmorSample(now) {
    global armor
    ; один знімок на обидві зони (рядки + ряд КД): ~13 мс, з них ~5 мс процесора
    if !IsObject(armor["grab"])
        armor["grab"] := ScreenGrab(0, ARMOR_BAR.yTop - 2, ARMOR_CD.x2 + 1, ARMOR_CD.y2 - ARMOR_BAR.yTop + 3)
    g := armor["grab"]
    if !g.Grab()
        return

    ; КД: зникнення рахуємо лише після двох промахів поспіль (від миготіння)
    if ArmorFindCd(g) {
        armor["cd"] := true, armor["cdMiss"] := 0
    } else if armor["cd"] {
        armor["cdMiss"] += 1
        if (armor["cdMiss"] >= 2) {
            armor["cd"] := false
            armor["cdEndAt"] := now
        }
    }

    v := ArmorReadBar(g)
    if (v < 0) {                       ; рядків не видно (теж з одним кадром запасу)
        armor["barMiss"] += 1
        if (armor["barMiss"] >= 2)
            armor["value"] := -1
    } else {
        armor["barMiss"] := 0
        armor["value"] := v
    }
    ; Низьке значення має протриматись 3 заміри поспіль (~0,5 с) без змін:
    ; коли вдягаєш бронік, рядок кілька кадрів "наповнюється" 0 → 100 —
    ; без цього рамка на мить спалахувала.
    v := armor["value"]
    if (v >= 0 && v < ArmorThreshold()) {
        armor["lowStreak"] := (Abs(v - armor["lowV"]) <= 1) ? armor["lowStreak"] + 1 : 1
        armor["lowV"] := v
    } else
        armor["lowStreak"] := 0
    low := armor["lowStreak"] >= 3 || (armor["mode"] != "" && armor["lowStreak"] >= 1)
    armor["mode"] := !low ? "" : armor["cd"] ? "cd" : "blink"
}

; Сила мигання: 1 — перші 2 с після кінця КД, далі за 3 с плавно до 0.
ArmorStrength(now) {
    global armor
    t := now - armor["cdEndAt"]
    return (t < 2000) ? 1.0 : (t < 5000) ? 1.0 - (t - 2000) / 3000 : 0.0
}

ArmorRender(now) {
    global armor
    if armor["suspend"]
        return
    dt := Min(now - armor["lastFrame"], 200)
    armor["lastFrame"] := now
    if (armor["mode"] = "cd") {
        ArmorFrameSet("E08A2A", 150)
        return
    }
    k := ArmorStrength(now)
    armor["phaseStd"] := Mod(armor["phaseStd"] + dt / 750, 1)           ; звичайне: ~1,3 раза/с
    armor["phaseStrong"] := Mod(armor["phaseStrong"] + dt / 240, 1)     ; сильне: різко, ~4 рази/с
    w := 0.5 - 0.5 * Cos(2 * 3.14159265 * armor["phaseStd"])
    aStd := 25 + 230 * Sqrt(w)                                          ; довше яскраве, коротке згасання
    aStrong := armor["phaseStrong"] < 0.5 ? 255 : 0
    ArmorFrameSet(k > 0.35 ? "FFD23A" : "FF2A1F", Round(aStd * (1 - k) + aStrong * k))
}

; ---------------------------------------------------------------------
;                       РАМКА НАВКОЛО РЯДКА
; ---------------------------------------------------------------------
ArmorFrameCreate() {
    global armor
    b := ARMOR_BAR, pad := 4, t := 4
    x := b.x1 - pad, y := b.yTop - pad
    w := (b.x2 - b.x1 + 1) + 2 * pad, h := (b.yBot - b.yTop + 1) + 2 * pad
    g := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale +E0x20 +E0x08000000")   ; клік крізь, без фокусу
    g.BackColor := "FF2A1F"
    g.Show("Hide x" x " y" y " w" w " h" h)
    ArmorExcludeFromCapture(g)
    ; прямокутник з дірою всередині — лишається тільки рамка
    WinSetRegion("0-0 " w "-0 " w "-" h " 0-" h " 0-0 "
               . t "-" t " " (w - t) "-" t " " (w - t) "-" (h - t) " " t "-" (h - t) " " t "-" t, g)
    WinSetTransparent(0, g)
    armor["gui"] := g, armor["alpha"] := 0, armor["color"] := "FF2A1F"
}

; Вікно не потрапляє у знімки екрана: ні в наш (інакше рамка збиває
; вимір рядка HP поруч), ні в OBS/скріни — у записах боді-камери її не буде.
; WDA_EXCLUDEFROMCAPTURE, Windows 10 2004+.
ArmorExcludeFromCapture(g) {
    try DllCall("SetWindowDisplayAffinity", "Ptr", g.Hwnd, "UInt", 0x11)
}

ArmorFrameSet(color, alpha) {
    global armor
    if !IsObject(armor["gui"])
        ArmorFrameCreate()
    g := armor["gui"]
    if (armor["color"] != color)
        g.BackColor := color, armor["color"] := color
    alpha := Max(1, Min(255, alpha))
    if (armor["alpha"] != alpha)
        WinSetTransparent(alpha, g), armor["alpha"] := alpha
    if !DllCall("IsWindowVisible", "Ptr", g.Hwnd)
        g.Show("NA")
}

ArmorFrameShow(show) {
    global armor
    if !show && IsObject(armor["gui"]) && DllCall("IsWindowVisible", "Ptr", armor["gui"].Hwnd)
        armor["gui"].Hide()
}
