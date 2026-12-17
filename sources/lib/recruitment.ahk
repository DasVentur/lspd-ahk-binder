; =====================================================================
;   recruitment.ahk — режим "Набір" (набір у LSPD через державну хвилю).
; =====================================================================
; У вкладці "Набір" — список можливих наборів на 4 години вперед, за
; часом ПЕРЕВІРКИ ХВИЛІ (за 65 хв до початку). Обираєш → "Почати набір".
; Хвиль завжди 3 (через 15 хв). Розклад, наприклад для набору о 21:00:
;
;   19:55  Перевірка хвилі   /d to ALL | Чи зайнята державна хвиля ... ?
;   20:00  Зайняти хвилю     /d to ALL | Займаю ... + текст для Discord у буфер
;   21:00  Хвиля 1           /d займаю → /gov відкрито набір → скрін → /d звільнив
;   21:15  Хвиля 2           /gov набір триває
;   21:30  Хвиля 3           /gov набір завершено
;
; Поверх гри — маленька плашка: наступний етап і відлік. Коли настає час,
; вона блимає (і пищить, якщо ввімкнено), а етап виконуєш сам
; (клавіші міняються у вкладці "Набір"):
;   F9        — виконати етап (зарано — треба натиснути двічі)
;   Shift+F9  — пропустити етап
;   Ctrl+F9   — двічі поспіль: зупинити набір
;   Esc       — перервати етап посеред виконання
;
; Перед стартом біндер перевіряє, що кожен текст у чат не довший за
; ліміт (170 символів разом із /gov), інакше гра його обріже.
; Скріни після кожного /gov: Набори\<дата час>\1 21-00.png ...
; Тексти етапів — config\recruitment.txt, решта — settings.ini [Recruitment].
; Стан набору пишеться в config\recruit_state.ini — після перезапуску
; біндера набір продовжується з того ж етапу.
; =====================================================================

RecruitFile      := ConfigDir "\recruitment.txt"
RecruitStateFile := ConfigDir "\recruit_state.ini"
RECRUIT_WAVES    := 3
RECRUIT_HOURS_AHEAD := 4

recruit := Map("active", false, "stages", [], "cur", 0, "start", ""
             , "gui", 0, "ctrls", 0, "shot", 0, "armedAt", 0, "stopArmedAt", 0
             , "msg", "", "msgUntil", 0, "alerted", 0, "doneAt", 0, "blink", false, "layout", "")
recruitSteps := Map()        ; id етапу → масив кроків з recruitment.txt
recruitHotkeysNow := []      ; зареєстровані хоткеї (щоб вимкнути при зміні)

RECRUIT_STAGE_LABELS := Map(
    "request",     "Перевірка хвилі",
    "occupy",      "Зайняти хвилю",
    "wave_first",  "Хвиля 1 — відкриття",
    "wave_middle", "Хвиля 2 — набір триває",
    "wave_last",   "Хвиля 3 — завершення"
)

RECRUIT_FILE_DEFAULT := "
(
; =====================================================================
;                LSPD Binder — ТЕКСТИ ЕТАПІВ НАБОРУ
; =====================================================================
; Кожен етап — як бінд у binds.txt: заголовок [id] Назва, далі кроки.
; Назви id не міняй (за ними біндер знає, коли який етап):
;   [request]     — за 65 хв до початку: запит у рацію
;   [occupy]      — за 60 хв: зайняти хвилю (+ текст для Discord у буфер)
;   [wave_first]  — перша хвиля (відкриття набору)
;   [wave_middle] — друга хвиля (набір триває)
;   [wave_last]   — третя хвиля (завершення набору)
;
; УВАГА: у чат гри влазить не більше 170 символів разом із /gov чи /d.
; Біндер перевіряє довжину перед стартом набору (ліміт — settings.ini,
; [Recruitment] chat_limit).
;
; Кроки:
;   KEY F6            — натиснути клавішу (F6 — відкрити чат)
;   TEXT "текст"      — вставити текст
;   WAIT 500          — пауза в мілісекундах
;   SCREENSHOT        — зробити скрін (у папку набору)
;   CLIPBOARD "текст" — після етапу лишити цей текст у буфері (для Discord)
;
; Змінні:
;   {start}  — початок набору (21:00)      {end}  — кінець набору (21:30)
;   {waves}  — усі хвилі: 21:00, 21:15, 21:30
;   {wave}   — час поточної хвилі          {req}  — вимоги (settings.ini)
;   {date} {time} {name} {badge} {dept} {rank} {discord} — як у біндах
; =====================================================================

[request] Запит у рацію департаменту
KEY F6
TEXT "/d to ALL | Чи зайнята державна хвиля для оповіщення населення на {waves}?"
KEY Enter

[occupy] Зайняти державну хвилю
KEY F6
TEXT "/d to ALL | Займаю державну хвилю для оповіщення населення на {waves}."
KEY Enter
CLIPBOARD "@LSPD @Куратор | Зайняв державну хвилю для оповіщення населення на {waves}. | {date}"

[wave_first] Відкриття набору
KEY F6
TEXT "/d to ALL | Займаю державну хвилю для оповіщення населення."
KEY Enter
WAIT 500
KEY F6
TEXT "/gov Шановні мешканці штату Quant! Відкрито набір до LSPD з {start} до {end}! Вимоги: {req}"
KEY Enter
WAIT 700
SCREENSHOT
KEY F6
TEXT "/d to ALL | Звільнив державну хвилю."
KEY Enter

[wave_middle] Набір триває
KEY F6
TEXT "/d to ALL | Займаю державну хвилю для оповіщення населення."
KEY Enter
WAIT 500
KEY F6
TEXT "/gov Шановні мешканці штату Quant! Набір до LSPD ще триває, до {end}. Вимоги: {req}"
KEY Enter
WAIT 700
SCREENSHOT
KEY F6
TEXT "/d to ALL | Звільнив державну хвилю."
KEY Enter

[wave_last] Завершення набору
KEY F6
TEXT "/d to ALL | Займаю державну хвилю для оповіщення населення."
KEY Enter
WAIT 500
KEY F6
TEXT "/gov Шановні мешканці штату Quant! Набір до LSPD завершено. Дякуємо всім, хто прийшов, — до зустрічі на службі! Не встигли? Подайте електронну заявку на порталі штату."
KEY Enter
WAIT 700
SCREENSHOT
KEY F6
TEXT "/d to ALL | Звільнив державну хвилю."
KEY Enter
)"

; ---------------------------------------------------------------------
;                       ФАЙЛ recruitment.txt
; ---------------------------------------------------------------------
LoadRecruitSteps() {
    global recruitSteps
    if !FileExist(RecruitFile)
        try FileAppend(StrReplace(RECRUIT_FILE_DEFAULT, "`n", "`r`n") "`r`n", RecruitFile, "UTF-8")
    recruitSteps := Map()
    if !FileExist(RecruitFile)
        return
    cur := 0
    Loop Parse, FileRead(RecruitFile, "UTF-8"), "`n", "`r" {
        line := Trim(A_LoopField)
        if (line = "" || SubStr(line, 1, 1) = ";")
            continue
        if RegExMatch(line, "^\[(\w+)\]", &m) {
            cur := []
            recruitSteps[StrLower(m[1])] := cur
            continue
        }
        if !IsObject(cur)
            continue
        if RegExMatch(line, "i)^KEY\s+(.+)$", &m)
            cur.Push({ action: "key", value: Trim(m[1]) })
        else if RegExMatch(line, 'i)^TEXT\s+"(.*)"$', &m)
            cur.Push({ action: "text", value: m[1] })
        else if RegExMatch(line, "i)^WAIT\s+(\d+)$", &m)
            cur.Push({ action: "wait", value: Integer(m[1]) })
        else if RegExMatch(line, "i)^SCREENSHOT$")
            cur.Push({ action: "screenshot", value: "" })
        else if RegExMatch(line, 'i)^CLIPBOARD\s+"(.*)"$', &m)
            cur.Push({ action: "clipboard", value: m[1] })
    }
}

; ---------------------------------------------------------------------
;                              РОЗКЛАД
; ---------------------------------------------------------------------
RecruitRequestBefore() => SafeInt(Cfg("Recruitment.request_before"), 65)
RecruitOccupyBefore()  => SafeInt(Cfg("Recruitment.occupy_before"), 60)
RecruitChatLimit()     => SafeInt(Cfg("Recruitment.chat_limit"), 170)

; Можливі набори: початок кратний 15 хв, а перевірка хвилі (за 65 хв) —
; від "щойно" (2 хв запасу) і до 4 годин уперед. → [{start, request}]
RecruitOptions() {
    reqB := RecruitRequestBefore()
    t := DateAdd(A_Now, reqB - 2, "Minutes")
    t := SubStr(t, 1, 12) "00"
    t := DateAdd(t, 1, "Minutes")                       ; секунди вгору
    mm := Integer(FormatTime(t, "mm"))
    t := DateAdd(t, Mod(15 - Mod(mm, 15), 15), "Minutes")
    list := []
    limit := DateAdd(A_Now, RECRUIT_HOURS_AHEAD * 60, "Minutes")
    Loop {
        req := DateAdd(t, -reqB, "Minutes")
        if (DateDiff(req, limit, "Seconds") > 0)
            break
        list.Push({ start: t, request: req })
        t := DateAdd(t, 15, "Minutes")
    }
    return list
}

BuildRecruitStages(start) {
    stages := []
    stages.Push({ id: "request", time: DateAdd(start, -RecruitRequestBefore(), "Minutes"), wave: "", status: "" })
    stages.Push({ id: "occupy",  time: DateAdd(start, -RecruitOccupyBefore(), "Minutes"), wave: "", status: "" })
    Loop RECRUIT_WAVES {
        t := DateAdd(start, 15 * (A_Index - 1), "Minutes")
        id := (A_Index = 1) ? "wave_first" : (A_Index = RECRUIT_WAVES) ? "wave_last" : "wave_middle"
        stages.Push({ id: id, time: t, wave: FormatTime(t, "HH:mm"), status: "" })
    }
    return stages
}

RecruitStageLabel(st) => RECRUIT_STAGE_LABELS[st.id]

RecruitWavesText(start, sep := ", ") {
    s := ""
    Loop RECRUIT_WAVES
        s .= (A_Index > 1 ? sep : "") FormatTime(DateAdd(start, 15 * (A_Index - 1), "Minutes"), "HH:mm")
    return s
}

; Підстановка змінних набору + звичайних змінних профілю.
RecruitExpand(text, st, start := "") {
    global recruit
    if (start = "")
        start := recruit["start"]
    text := StrReplace(text, "{start}", FormatTime(start, "HH:mm"))
    text := StrReplace(text, "{end}", FormatTime(DateAdd(start, 15 * (RECRUIT_WAVES - 1), "Minutes"), "HH:mm"))
    text := StrReplace(text, "{waves}", RecruitWavesText(start))
    text := StrReplace(text, "{wave}", st.wave)
    text := StrReplace(text, "{req}", Cfg("Recruitment.requirements"))
    return ExpandVars(text)
}

; Перевіряє, що кожен TEXT-крок (те, що йде в чат) не довший за ліміт.
; → { maxLen, maxText, errors: ["Хвиля 1 — відкриття: 181 символ", ...] }
RecruitCheckTexts(start, req := "") {
    global recruitSteps, Settings
    if (req != "") {
        saved := Cfg("Recruitment.requirements")
        Settings["Recruitment.requirements"] := req
    }
    limit := RecruitChatLimit()
    res := { maxLen: 0, maxText: "", errors: [] }
    for st in BuildRecruitStages(start) {
        if !recruitSteps.Has(st.id)
            continue
        for step in recruitSteps[st.id] {
            if (step.action != "text")
                continue
            s := RecruitExpand(step.value, st, start)
            n := StrLen(s)
            if (n > res.maxLen)
                res.maxLen := n, res.maxText := s
            if (n > limit)
                res.errors.Push(RecruitStageLabel(st) ": " n " символів (" SubStr(s, 1, 40) "…)")
        }
    }
    if (req != "")
        Settings["Recruitment.requirements"] := saved
    return res
}

; ---------------------------------------------------------------------
;                        СТАРТ / СТОП / СТАН
; ---------------------------------------------------------------------
; start — YYYYMMDDHHMISS початку першої хвилі. Повертає "" або текст помилки.
StartRecruitment(start) {
    global recruit
    LoadRecruitSteps()
    chk := RecruitCheckTexts(start)
    if chk.errors.Length {
        msg := "Деякі тексти довші за " RecruitChatLimit() " символів — гра їх обріже:`n`n"
        for e in chk.errors
            msg .= "• " e "`n"
        return msg "`nСкороти вимоги у вкладці або тексти в recruitment.txt."
    }
    recruit["start"] := start
    recruit["stages"] := BuildRecruitStages(start)
    recruit["shot"] := 0
    ActivateRecruitment()
    SaveRecruitState()
    return ""
}

ActivateRecruitment() {
    global recruit
    recruit["active"] := true
    recruit["alerted"] := 0
    recruit["doneAt"] := 0
    recruit["msg"] := ""
    recruit["cur"] := NextPendingStage()
    SetTimer(RecruitTick, 250)
    RecruitTabRefresh()
    RecruitTick()
}

StopRecruitment(reason := "") {
    global recruit
    recruit["active"] := false
    SetTimer(RecruitTick, 0)
    DestroyRecruitOverlay()
    try FileDelete(RecruitStateFile)
    RecruitTabRefresh()
    if (reason != "")
        TrayTip(reason, "LSPD Binder — набір")
}

NextPendingStage() {
    global recruit
    for i, st in recruit["stages"]
        if (st.status = "")
            return i
    return 0
}

SaveRecruitState() {
    global recruit
    statuses := ""
    for i, st in recruit["stages"]
        statuses .= (i > 1 ? "," : "") st.status
    try {
        IniWrite(recruit["start"], RecruitStateFile, "State", "start")
        IniWrite(statuses, RecruitStateFile, "State", "statuses")
        IniWrite(recruit["shot"], RecruitStateFile, "State", "shots")
    }
}

; Біндер перезапустили посеред набору — продовжуємо з того ж етапу.
RestoreRecruitState() {
    global recruit
    if !FileExist(RecruitStateFile)
        return
    try {
        start := IniRead(RecruitStateFile, "State", "start")
        sts   := StrSplit(IniRead(RecruitStateFile, "State", "statuses", ""), ",")
        shots := Integer(IniRead(RecruitStateFile, "State", "shots", "0"))
    } catch {
        try FileDelete(RecruitStateFile)
        return
    }
    if (DateDiff(DateAdd(start, 60, "Minutes"), A_Now, "Seconds") < 0) {   ; давно минув
        try FileDelete(RecruitStateFile)
        return
    }
    LoadRecruitSteps()
    recruit["start"] := start
    recruit["stages"] := BuildRecruitStages(start)
    for i, st in recruit["stages"]
        if (i <= sts.Length)
            st.status := sts[i]
    recruit["shot"] := shots
    if !NextPendingStage() {
        try FileDelete(RecruitStateFile)
        return
    }
    ActivateRecruitment()
    TrayTip("Набір о " FormatTime(start, "HH:mm") " продовжується з того ж етапу.", "LSPD Binder — набір")
}

RecruitShotsDir() {
    d := Trim(Cfg("Recruitment.screenshots_dir"))
    return (d != "") ? d : A_ScriptDir "\Набори"
}

RecruitFolder() {
    global recruit
    return RecruitShotsDir() "\" FormatTime(recruit["start"], "yyyy-MM-dd HH-mm")
}

; ---------------------------------------------------------------------
;                          ГАРЯЧІ КЛАВІШІ
; ---------------------------------------------------------------------
RecruitHotkeyCondition(*) {
    global recruit
    if !recruit["active"]
        return false
    app := Trim(Cfg("Recruitment.app"))
    return (app = "") ? true : WinActive("ahk_exe " app)
}

ApplyRecruitHotkeys() {
    global recruitHotkeysNow
    HotIf(RecruitHotkeyCondition)
    for pair in recruitHotkeysNow
        try Hotkey(pair[1], pair[2], "Off")
    recruitHotkeysNow := []
    for pair in [["Recruitment.hotkey", RecruitRunHotkey], ["Recruitment.skip_hotkey", RecruitSkipHotkey]
               , ["Recruitment.stop_hotkey", RecruitStopHotkey]] {
        key := ResolveTriggerKey(Trim(Cfg(pair[1])))
        if (key = "")
            continue
        try {
            Hotkey(key, pair[2], "On")
            recruitHotkeysNow.Push([key, pair[2]])
        } catch as e {
            TrayTip("Клавіша набору [" key "] не розпізнана: " e.Message, "LSPD Binder")
        }
    }
    HotIf()
    LoadRecruitSteps()
}

RecruitRunHotkey(*) {
    RunRecruitStage(false)
}
RecruitSkipHotkey(*) {
    SkipRecruitStage()
}
RecruitStopHotkey(*) {
    global recruit
    if (A_TickCount - recruit["stopArmedAt"] < 3000) {
        recruit["stopArmedAt"] := 0
        StopRecruitment("Набір зупинено.")
        return
    }
    recruit["stopArmedAt"] := A_TickCount
    RecruitMsg(Cfg("Recruitment.stop_hotkey") " ще раз — зупинити набір", 3000)
}

; ---------------------------------------------------------------------
;                         ВИКОНАННЯ ЕТАПУ
; ---------------------------------------------------------------------
; force = true — без перевірки "ще рано" (кнопка у вкладці).
RunRecruitStage(force := false) {
    global recruit, recruitSteps, bindBusy
    if !recruit["active"] || !recruit["cur"] || bindBusy
        return
    st := recruit["stages"][recruit["cur"]]
    secs := DateDiff(st.time, A_Now, "Seconds")
    if !force && (secs > 0) && (A_TickCount - recruit["armedAt"] > 3000) {
        recruit["armedAt"] := A_TickCount
        RecruitMsg("Ще рано! " Cfg("Recruitment.hotkey") " ще раз — надіслати зараз", 3000)
        return
    }
    recruit["armedAt"] := 0
    if !recruitSteps.Has(st.id) || recruitSteps[st.id].Length = 0 {
        RecruitMsg("Етапу [" st.id "] немає в recruitment.txt", 6000)
        st.status := "skip"
        AdvanceRecruit()
        return
    }

    ok := RunStepList(recruitSteps[st.id], (t) => RecruitExpand(t, st), (step) => RecruitExtraStep(step, st))
    if !ok {
        RecruitMsg("Перервано. " Cfg("Recruitment.hotkey") " — ще раз", 6000)
        return
    }
    st.status := "done"
    AdvanceRecruit()
    if (st.id = "occupy")
        RecruitMsg("Discord → State: Ctrl+V", 30000)
}

SkipRecruitStage() {
    global recruit
    if !recruit["active"] || !recruit["cur"]
        return
    recruit["stages"][recruit["cur"]].status := "skip"
    AdvanceRecruit()
    RecruitMsg("Етап пропущено", 2500)
}

AdvanceRecruit() {
    global recruit
    recruit["cur"] := NextPendingStage()
    recruit["alerted"] := 0
    recruit["msg"] := ""
    SaveRecruitState()
    if !recruit["cur"] {
        recruit["doneAt"] := A_TickCount
        try FileDelete(RecruitStateFile)
    }
    RecruitTabRefresh()
    RecruitTick()
}

; Додаткові кроки для RunStepList (SCREENSHOT).
RecruitExtraStep(step, st) {
    global recruit
    if (step.action != "screenshot") || !CfgBool("Recruitment.screenshots")
        return true
    folder := RecruitFolder()
    try DirCreate(folder)
    recruit["shot"] += 1
    shotFile := folder "\" recruit["shot"] " " StrReplace(st.wave != "" ? st.wave : FormatTime(, "HH:mm"), ":", "-") ".png"
    g := recruit["gui"]
    if IsObject(g)
        try g.Hide()          ; плашку на скріні не треба
    ArmorSuspend(true)        ; і рамку броніка теж
    Sleep(60)
    ok := CaptureScreenToPng(shotFile)
    ArmorSuspend(false)
    if IsObject(g) && recruit["active"]
        try g.Show("NA")
    if !ok
        RecruitMsg("Не вдалося зберегти скрін", 4000)
    return true
}

; Знімок усього основного екрана в PNG (GDI + GDI+).
CaptureScreenToPng(file) {
    w := A_ScreenWidth, h := A_ScreenHeight
    hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
    hdc := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", w, "Int", h, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdc, "Ptr", hbm, "Ptr")
    DllCall("BitBlt", "Ptr", hdc, "Int", 0, "Int", 0, "Int", w, "Int", h
          , "Ptr", hdcScreen, "Int", 0, "Int", 0, "UInt", 0x00CC0020 | 0x40000000)  ; SRCCOPY | CAPTUREBLT
    DllCall("SelectObject", "Ptr", hdc, "Ptr", obm)
    DllCall("DeleteDC", "Ptr", hdc)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)

    ok := false
    try {
        GdipStartup()
        pBmp := 0
        if (DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm, "Ptr", 0, "Ptr*", &pBmp) = 0) && pBmp {
            clsid := Buffer(16)
            DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid)  ; PNG
            ok := (DllCall("gdiplus\GdipSaveImageToFile", "Ptr", pBmp, "WStr", file, "Ptr", clsid, "Ptr", 0) = 0)
            DllCall("gdiplus\GdipDisposeImage", "Ptr", pBmp)
        }
    }
    DllCall("DeleteObject", "Ptr", hbm)
    return ok
}

FmtSecs(s) {
    s := Abs(s)
    return (s >= 3600) ? Format("{}:{:02}:{:02}", s // 3600, Mod(s, 3600) // 60, Mod(s, 60))
                       : Format("{:02}:{:02}", s // 60, Mod(s, 60))
}



; "через 1 год 05 хв" / "через 12 хв" / "зараз"
FmtUntil(t) {
    m := DateDiff(t, A_Now, "Minutes")
    if (DateDiff(t, A_Now, "Seconds") <= 0)
        return "зараз"
    if (m < 1)
        return "менш ніж за хвилину"
    return "через " (m >= 60 ? (m // 60) " год " Format("{:02}", Mod(m, 60)) " хв" : m " хв")
}

; ---------------------------------------------------------------------
;                       ПЛАШКА ПОВЕРХ ГРИ
; ---------------------------------------------------------------------
; Два рядки, нічого зайвого:
;   Перевірка хвилі · 19:55
;   через 12:34              ← або  "F9 — надіслати" (блимає), або підказка
RecruitMsg(text, ms) {
    global recruit
    recruit["msg"] := text
    recruit["msgUntil"] := A_TickCount + ms
    RecruitTick()
}

CreateRecruitOverlay() {
    global recruit
    g := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x20 +E0x08000000")   ; клік крізь, без фокусу
    g.BackColor := "101010"
    g.MarginX := 12, g.MarginY := 7
    c := Map()
    g.SetFont("s11 Bold cE6E6E6", "Segoe UI")
    c["l1"] := g.Add("Text", "w300", "")
    g.SetFont("s11 Bold c9A9A9A", "Segoe UI")
    c["l2"] := g.Add("Text", "w300 y+1", "")
    recruit["gui"] := g
    recruit["ctrls"] := c

    x := Trim(Cfg("Recruitment.overlay_x")), y := Trim(Cfg("Recruitment.overlay_y"))
    g.Show("Hide AutoSize")
    g.GetPos(, , &gw, &gh)
    g.Move(x != "" ? x : A_ScreenWidth - gw - 20, y != "" ? y : Round(A_ScreenHeight * 0.30))
    WinSetTransparent(215, g)
}

DestroyRecruitOverlay() {
    global recruit
    if IsObject(recruit["gui"])
        try recruit["gui"].Destroy()
    recruit["gui"] := 0
    recruit["ctrls"] := 0
}

SetIfChanged(ctrl, value) {
    if (ctrl.Value != value)
        ctrl.Value := value
}

SetColorIfChanged(ctrl, color) {
    static last := Map()
    if !last.Has(ctrl.Hwnd) || last[ctrl.Hwnd] != color {
        last[ctrl.Hwnd] := color
        ctrl.SetFont("c" color)
    }
}

RecruitTick() {
    global recruit
    if !recruit["active"]
        return
    now := A_TickCount
    msg := (now < recruit["msgUntil"]) ? recruit["msg"] : ""

    if !recruit["cur"] && (now - recruit["doneAt"] > 10000) {   ; підсумок показали — вимикаємо
        StopRecruitment()
        return
    }

    app := Trim(Cfg("Recruitment.app"))
    if (app != "") && !WinActive("ahk_exe " app) {
        if IsObject(recruit["gui"])
            try recruit["gui"].Hide()
        return
    }
    if !IsObject(recruit["gui"])
        CreateRecruitOverlay()
    g := recruit["gui"], c := recruit["ctrls"]

    if !recruit["cur"] {
        SetIfChanged(c["l1"], "✔ Набір завершено")
        SetIfChanged(c["l2"], recruit["shot"] ? "Скрінів: " recruit["shot"] " — папка «Набори»" : "")
        SetColorIfChanged(c["l2"], "9A9A9A")
    } else {
        st := recruit["stages"][recruit["cur"]]
        SetIfChanged(c["l1"], RecruitStageLabel(st) " · " FormatTime(st.time, "HH:mm"))
        secs := DateDiff(st.time, A_Now, "Seconds")
        if (msg != "") {
            SetIfChanged(c["l2"], msg)
            SetColorIfChanged(c["l2"], "7FB2FF")
        } else if (secs > 0) {
            SetIfChanged(c["l2"], "через " FmtSecs(secs))
            SetColorIfChanged(c["l2"], "9A9A9A")
        } else {
            if (recruit["alerted"] != recruit["cur"]) {
                recruit["alerted"] := recruit["cur"]
                if CfgBool("Recruitment.sound")
                    SetTimer(() => (SoundBeep(1100, 120), SoundBeep(1400, 160)), -1)
            }
            recruit["blink"] := !recruit["blink"]
            SetIfChanged(c["l2"], Cfg("Recruitment.hotkey") " — надіслати" (secs < -60 ? "  (+" FmtSecs(secs) ")" : ""))
            SetColorIfChanged(c["l2"], recruit["blink"] ? "FFD24A" : "FF7A5A")
        }
    }
    if !DllCall("IsWindowVisible", "Ptr", g.Hwnd)
        g.Show("NA")
}

; =====================================================================
;                           ВКЛАДКА "НАБІР"
; =====================================================================
; Поки набору немає — список можливих наборів (за часом перевірки хвилі).
; Коли набір іде — той самий список показує етапи і їхній стан.
BuildRecruitPage(g) {
    global mainWin, recruit
    ctrls := []
    options := []

    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    title := g.Add("Text", "x16 y114 w424", "")
    ctrls.Push(title)
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")

    lv := g.Add("ListView", "x16 y138 w424 h296 -Multi NoSortHdr Background191919 cAFAFAF", ["", "", ""])
    DllCall("uxtheme\SetWindowTheme", "Ptr", lv.Hwnd, "Str", "DarkMode_Explorer", "Ptr", 0)
    hHeader := SendMessage(0x101F, 0, 0, lv.Hwnd)  ; LVM_GETHEADER
    DllCall("uxtheme\SetWindowTheme", "Ptr", hHeader, "Str", "DarkMode_ItemsView", "Ptr", 0)
    SetHeaderTextColor(lv, hHeader, 0xC8C8C8)
    SendMessage(0x1036, 0x20, 0x20, lv.Hwnd)      ; FULLROWSELECT
    ctrls.Push(lv)
    g.SetFont("s9 c777777", "Segoe UI")
    status := g.Add("Text", "x16 y440 w424 h36", "")
    ctrls.Push(status)
    g.SetFont("s10 cAFAFAF", "Segoe UI")

    ; кнопки: у режимі вибору видно лише "Почати", під час набору — решту
    btnStart := AddBtn(g, "x16 y490 w170 h30", "▶ Почати набір", (*) => OnStart())
    btnRun   := AddBtn(g, "x16 y490 w140 h30", "⚡ Виконати етап", (*) => RunRecruitStageFromTab(g))
    btnSkip  := AddBtn(g, "x162 y490 w120 h30", "⏭ Пропустити", (*) => SkipRecruitStage())
    btnStop  := AddBtn(g, "x288 y490 w120 h30", "⏹ Зупинити", (*) => OnStop())
    ctrls.Push(btnStart, btnRun, btnSkip, btnStop)

    ; --- права колонка ---
    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x460 y114 w374", "Вимоги до кандидатів  {req}"))
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")
    eReq := g.Add("Edit", "x460 y138 w374 h48 Multi -VScroll Background333333 cAFAFAF", Cfg("Recruitment.requirements"))
    ctrls.Push(eReq)
    g.SetFont("s9 Norm", "Segoe UI")
    lenInfo := g.Add("Text", "x460 y190 w374 h32", "")
    ctrls.Push(lenInfo)
    g.SetFont("s10 cAFAFAF", "Segoe UI")
    rowShots := AddCheckRow(g, 460, 226, 374, "Скрін після кожного /gov", CfgBool("Recruitment.screenshots")
        , (v) => SetCfg("Recruitment.screenshots", v))
    rowSound := AddCheckRow(g, 460, 252, 374, "Пискнути, коли настав час етапу", CfgBool("Recruitment.sound")
        , (v) => SetCfg("Recruitment.sound", v))
    ctrls.Push(rowShots["cb"], rowShots["lbl"], rowSound["cb"], rowSound["lbl"])
    ; клавіші в грі — клік по кнопці й натиснути потрібну комбінацію
    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x460 y284 w374", "Клавіші в грі"))
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")
    pickers := Map()
    for i, row in [["hotkey", "Виконати етап"], ["skip_hotkey", "Пропустити етап"], ["stop_hotkey", "Зупинити (двічі)"]] {
        y := 306 + (i - 1) * 31
        ctrls.Push(g.Add("Text", "x460 y" (y + 4) " w170", row[2]))
        pickers[row[1]] := AddKeyPicker(g, "x636 y" y " w198 h26", Trim(Cfg("Recruitment." row[1])), RecruitKeySetter(row[1], g))
        ctrls.Push(pickers[row[1]]["btn"])
    }
    g.SetFont("s9 c777777", "Segoe UI")
    hint := g.Add("Text", "x460 y442 w374 h36", "Esc — перервати етап посеред виконання. Ліміт символів`nі решта опцій — settings.ini [Recruitment].")
    ctrls.Push(hint)
    g.SetFont("s10 cAFAFAF", "Segoe UI")
    btnShots := AddBtn(g, "x460 y404 w180 h30", "📂 Папка скрінів", (*) => OpenShots())
    btnTexts := AddBtn(g, "x646 y404 w188 h30", "📝 Тексти етапів", (*) => Run('notepad.exe "' RecruitFile '"'))
    ctrls.Push(btnShots, btnTexts)

    ; ---------------- логіка ----------------
    FillOptions() {
        sel := lv.GetNext()
        selStart := (sel && sel <= options.Length) ? options[sel].start : ""
        options := RecruitOptions()
        lv.Opt("-Redraw")
        lv.Delete()
        today := FormatTime(, "yyyyMMdd")
        for o in options {
            day := (SubStr(o.request, 1, 8) = today) ? "" : "завтра "
            lv.Add(o.start = selStart ? "Select Focus" : "", day FormatTime(o.request, "HH:mm")
                 , RecruitWavesText(o.start, " · "), FmtUntil(o.request))
        }
        if !lv.GetNext() && options.Length
            lv.Modify(1, "Select Focus")
        lv.Opt("+Redraw")
    }

    FillStages() {
        lv.Opt("-Redraw")
        lv.Delete()
        for i, st in recruit["stages"] {
            s := (st.status = "done") ? "✔ готово" : (st.status = "skip") ? "⏭ пропущено"
               : (i = recruit["cur"]) ? "▶ " FmtUntil(st.time) : ""
            lv.Add(i = recruit["cur"] ? "Select" : "", FormatTime(st.time, "HH:mm"), RecruitStageLabel(st), s)
        }
        lv.Opt("+Redraw")
    }

    ; Перемальовує вкладку під поточний режим (вибір / набір іде).
    Update(*) {
        active := recruit["active"]
        title.Value := active ? "Набір " RecruitWavesText(recruit["start"], " · ") : "Обери набір — за часом перевірки хвилі"
        lv.ModifyCol(1, active ? 52 : 86,  active ? "Час" : "Перевірка")
        lv.ModifyCol(2, active ? 236 : 190, active ? "Етап" : "Хвилі /gov")
        lv.ModifyCol(3, active ? 112 : 124, active ? "" : "")
        if active
            FillStages()
        else
            FillOptions()
        status.Value := active
            ? (recruit["cur"] ? "У грі: " Cfg("Recruitment.hotkey") " — виконати етап, коли настане час." : "Набір завершено.")
              . (recruit["shot"] ? "  Скрінів: " recruit["shot"] "." : "")
            : "Перевірка — за " RecruitRequestBefore() " хв до 1-ї хвилі. Подвійний клік або «Почати набір»."
        if (mainWin && mainWin["page"] = "recruit") {
            btnStart.Visible := !active
            btnRun.Visible := btnSkip.Visible := btnStop.Visible := active
        }
        UpdateLen()
    }

    UpdateLen(*) {
        start := recruit["active"] ? recruit["start"] : (options.Length ? options[1].start : RecruitOptions()[1].start)
        chk := RecruitCheckTexts(start, Trim(RegExReplace(eReq.Value, "\R", " ")))
        limit := RecruitChatLimit()
        ok := chk.maxLen <= limit
        lenInfo.SetFont(ok ? "c6FBF73" : "cFF6A5A")
        lenInfo.Value := "Найдовший текст у чат: " chk.maxLen " / " limit (ok ? "  ✔" : "  ✖ гра обріже — скороти вимоги")
    }

    OnStart(*) {
        if recruit["active"]
            return
        row := lv.GetNext()
        if !row || row > options.Length
            return
        o := options[row]
        err := StartRecruitment(o.start)
        if (err != "")
            MsgBox(err, "LSPD Binder — набір", "Icon! Owner" g.Hwnd)
    }

    OnStop() {
        if MsgBox("Зупинити набір " RecruitWavesText(recruit["start"], " · ") "?", "LSPD Binder", "YesNo Icon? Owner" g.Hwnd) = "Yes"
            StopRecruitment("Набір зупинено.")
    }

    OpenShots() {
        d := (recruit["active"] && recruit["shot"]) ? RecruitFolder() : RecruitShotsDir()
        try DirCreate(d)
        Run('explorer.exe "' d '"')
    }

    Refresh() {
        eReq.Value := Cfg("Recruitment.requirements")
        rowShots["cb"].Value := CfgBool("Recruitment.screenshots")
        rowSound["cb"].Value := CfgBool("Recruitment.sound")
        for name, pk in pickers
            pk["set"](Trim(Cfg("Recruitment." name)))
        Update()
    }

    lv.OnEvent("DoubleClick", OnStart)
    eReq.OnEvent("Change", (*) => (SetCfg("Recruitment.requirements", Trim(RegExReplace(eReq.Value, "\R", " "))), UpdateLen()))

    mainWin["recruit"] := Map("update", Update)
    Refresh()
    SetTimer(RecruitTabTimer, 20000)

    return Map("ctrls", ctrls, "refresh", Refresh, "onShow", Update
             , "subtitle", "Набір через державну хвилю: 3 хвилі, плашка з відліком поверх гри, /d і /gov по F9, скріни.")
}

; Обробник кнопки вибору клавіші набору. Головна клавіша обов'язкова,
; і три клавіші не можуть збігатися.
RecruitKeySetter(name, g) {
    return Set
    Set(k) {
        if (k = "" && name = "hotkey") {
            MsgBox("Без клавіші «Виконати етап» набір у грі не запустити — обери будь-яку.", "LSPD Binder", "Icon! Owner" g.Hwnd)
            return false
        }
        for other in ["hotkey", "skip_hotkey", "stop_hotkey"]
            if (other != name && k != "" && ResolveTriggerKey(k) = ResolveTriggerKey(Trim(Cfg("Recruitment." other)))) {
                MsgBox(k " уже стоїть на іншу дію набору.", "LSPD Binder", "Icon! Owner" g.Hwnd)
                return false
            }
        SetCfg("Recruitment." name, k)
        ApplyRecruitHotkeys()
        RecruitTabRefresh()
        return true
    }
}

; Раз на 20 с оновлює "через N хв" і список можливих наборів.
RecruitTabTimer() {
    global mainWin
    if !IsObject(mainWin) || !mainWin.Has("recruit") {
        SetTimer(RecruitTabTimer, 0)
        return
    }
    RecruitTabRefresh()
}

RecruitTabRefresh() {
    global mainWin
    if IsObject(mainWin) && mainWin.Has("recruit")
        try mainWin["recruit"]["update"]()
}

; Кнопка у вкладці: перемикаємось у гру і виконуємо етап там
; (тексти мають іти в чат гри, а не у вікно біндера).
RunRecruitStageFromTab(g) {
    global recruit
    if !recruit["active"] || !recruit["cur"]
        return
    app := Trim(Cfg("Recruitment.app"))
    if (app = "") || !WinExist("ahk_exe " app) {
        MsgBox("Гра (" (app != "" ? app : "?") ") не запущена. Етап виконується в чаті гри.", "LSPD Binder", "Icon! Owner" g.Hwnd)
        return
    }
    WinActivate("ahk_exe " app)
    if !WinWaitActive("ahk_exe " app, , 3)
        return
    Sleep(400)
    RunRecruitStage(true)
}
