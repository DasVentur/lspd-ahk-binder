; =====================================================================
;   bodycam.ahk — нагадування про боді-камеру (детект робочої зміни, Quant RP)
; =====================================================================
; Раз на секунду, і ЛИШЕ коли GTA у фокусі, біндер шукає на екрані (1920x1080)
; маленькі еталони:
;   "Ти розпочав робочу зміну!"  -> почалась зміна, блимає "ВДЯГНИ БОДІ-КАМЕРУ"
;   плашка "BODYCAM" знизу зліва  -> камера увімкнена, блимання припиняється
;   "Ти закінчив робочу зміну!"  -> зміна закінчена
; GTA закрилась -> зміна вважається закінченою.
; Повторне "розпочав робочу зміну" під час зміни = нова зміна (нагадування знову).
; Еталони вбудовані в exe і розпаковуються в %TEMP%\LSPD_Binder
; (див. InstallShiftTemplates у головному файлі).
; Вмикається/вимикається: settings.ini → [General] bodycam_reminder,
; вкладка "Загальне" або пункт у треї.
; Детект зміни потрібен і підсвічуванню броніка (armor.ahk), тому таймери
; працюють, якщо ввімкнене хоча б одне з двох; напис про камеру — лише
; коли ввімкнене нагадування.

BODYCAM_TRAY := "Нагадування про боді-камеру"

shiftWatchOn    := false
shiftTimersOn   := false
shiftOn         := false
bodycamSeen     := false
lastStartSeen   := -100000
lastBodycamAt   := -100000   ; коли востаннє бачили плашку BODYCAM (для броніка)
shiftAlertGui   := 0
shiftAlertShown := false
shiftTplDir     := ""

InitShiftWatch() {
    global shiftTplDir
    try {
        shiftTplDir := A_Temp "\LSPD_Binder"
        DirCreate(shiftTplDir)
        InstallShiftTemplates(shiftTplDir)
    } catch {
        shiftTplDir := ""
    }
    SetShiftWatch(CfgBool("General.bodycam_reminder"), false)
}

; Вмикає/вимикає нагадування. save=true — запам'ятати в settings.ini.
SetShiftWatch(on, save := true) {
    global shiftWatchOn, shiftTimersOn, shiftTplDir
    on := on ? 1 : 0
    if (on && shiftTplDir = "") {
        on := 0
        TrayTip("Не вдалося підготувати еталони для нагадування про боді-камеру.", "LSPD Binder")
    }
    shiftWatchOn := on
    try (on ? A_TrayMenu.Check(BODYCAM_TRAY) : A_TrayMenu.Uncheck(BODYCAM_TRAY))
    if !on
        ShiftAlertShow(false)
    UpdateShiftTimers()
    if save
        SetCfg("General.bodycam_reminder", on)
    SyncMainWindowCheck("bodycam", on)
}

; Детект зміни потрібен, якщо ввімкнене нагадування про камеру або бронік.
ShiftDetectNeeded() {
    global shiftWatchOn, armor
    return shiftWatchOn || (IsSet(armor) && IsObject(armor) && armor["on"])
}

UpdateShiftTimers() {
    global shiftTimersOn
    need := ShiftDetectNeeded()
    if need && !shiftTimersOn {
        SetTimer(ShiftWatchTick, 1000)
        SetTimer(ShiftBlinkTick, 500)
        shiftTimersOn := true
    } else if !need && shiftTimersOn {
        SetTimer(ShiftWatchTick, 0)
        SetTimer(ShiftBlinkTick, 0)
        shiftTimersOn := false
        EndShift()
    }
}

; Чи ти зараз на зміні: було "Ти розпочав робочу зміну!" (і ще не було
; "закінчив"), або щойно видно плашку BODYCAM (біндер запустили посеред зміни).
IsOnShift() {
    global shiftOn, lastBodycamAt
    return shiftOn || (A_TickCount - lastBodycamAt < 5000)
}

ToggleShiftWatch(*) {
    global shiftWatchOn
    SetShiftWatch(!shiftWatchOn)
}

; Після ручної правки settings.ini.
SyncShiftWatchFromSettings() {
    global shiftWatchOn
    want := CfgBool("General.bodycam_reminder")
    if (want != shiftWatchOn)
        SetShiftWatch(want, false)
}

; Пошук еталона в зоні екрана. Порівнюються білі літери й темний фон навколо
; них (рожевий колір в еталоні = "не важливо").
FindShiftTpl(name, x1, y1, x2, y2) {
    global shiftTplDir
    try return ImageSearch(&fx, &fy, x1, y1, x2, y2, "*85 *TransFF00FF " shiftTplDir "\" name ".png")
    return false
}

ShiftWatchTick() {
    global shiftWatchOn, shiftOn, bodycamSeen, lastStartSeen, lastBodycamAt, armor
    if !ShiftDetectNeeded()
        return

    if !WinExist("ahk_exe GTA5.exe") {
        if shiftOn
            EndShift()
        return
    }
    if !WinActive("ahk_exe GTA5.exe") {
        ShiftAlertShow(false)   ; поза грою нічого не блимає і нічого не шукаємо
        return
    }

    CoordMode("Pixel", "Screen")

    ; сповіщення з'являються стовпчиком над іконкою зброї внизу по центру
    if FindShiftTpl("shift_start", 860, 780, 1010, 1060) {
        ; одне й те саме сповіщення висить кілька секунд - рахуємо його один раз
        if (A_TickCount - lastStartSeen > 15000) {
            shiftOn := true
            bodycamSeen := false
        }
        lastStartSeen := A_TickCount
    } else if shiftOn && FindShiftTpl("shift_end", 860, 780, 1010, 1060) {
        EndShift()
        return
    }

    ; плашку BODYCAM шукаємо, поки не побачили камеру на цій зміні, а для
    ; броніка — завжди (по ній видно, що ти на зміні, навіть без сповіщення)
    armorOn := IsObject(armor) && armor["on"]
    if ((shiftOn && !bodycamSeen) || armorOn) && FindShiftTpl("bodycam_on", 340, 970, 470, 1020) {
        lastBodycamAt := A_TickCount
        if shiftOn
            bodycamSeen := true
    }

    if !(shiftOn && !bodycamSeen)
        ShiftAlertShow(false)
}

; Окремий легкий таймер лише для блимання (нічого не шукає на екрані)
ShiftBlinkTick() {
    global shiftWatchOn, shiftOn, bodycamSeen, shiftAlertShown
    if shiftWatchOn && shiftOn && !bodycamSeen && WinActive("ahk_exe GTA5.exe")
        ShiftAlertShow(!shiftAlertShown)
    else if shiftAlertShown
        ShiftAlertShow(false)
}

EndShift() {
    global shiftOn, bodycamSeen, lastStartSeen
    shiftOn := false
    bodycamSeen := false
    lastStartSeen := -100000   ; наступне "розпочав" одразу рахується як нова зміна
    ShiftAlertShow(false)
}

ShiftAlertShow(show) {
    global shiftAlertGui, shiftAlertShown
    if !show {
        if shiftAlertShown && IsObject(shiftAlertGui)
            try shiftAlertGui.Hide()
        shiftAlertShown := false
        return
    }
    if !IsObject(shiftAlertGui) {
        w := 560, h := 52
        g := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x20 -DPIScale")
        g.BackColor := "C62828"
        g.MarginX := 0, g.MarginY := 0
        g.SetFont("s20 bold cFFFFFF", "Segoe UI")
        g.Add("Text", "x0 y0 w" w " h" h " Center +0x200", "⚠  ВДЯГНИ БОДІ-КАМЕРУ  ⚠")
        g.Show("x" (A_ScreenWidth - w) // 2 " y" (A_ScreenHeight - 360) " w" w " h" h " NA Hide")
        WinSetTransparent(235, g)
        shiftAlertGui := g
    }
    try shiftAlertGui.Show("NA")
    shiftAlertShown := true
}
