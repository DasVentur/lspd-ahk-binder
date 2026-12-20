; =====================================================================
;   hr_reports.ahk — меню готових звітів (шаблонів) для Discord.
; =====================================================================
; У Discord натискаєш Ctrl + ; (на укр. розкладці Ctrl + Ж) → знизу
; з'являється меню з твоїми шаблонами. Цифра або клік вставляє текст
; шаблону в поле повідомлення, підставивши змінні:
;
;   {cursor}  — сюди стане курсор після вставки (вписати людину тощо)
;   {sign}    — підпис із вкладки "Кадрові звіти" (settings.ini → sign)
;   {link}    — посилання на повідомлення Discord, якщо воно скопійоване
;               (якщо в буфері щось інше — зникає разом із пробілом перед ним)
;   {clip}    — будь-який скопійований текст (теж зникає, якщо буфер порожній)
;   {date} {time} {name} {badge} {dept} {rank} {discord} — як у біндах
;   {waves} {recruit_date} {accepted} {shots} — хвилі, дата, скільки прийнято
;               і скріни набору. Якщо вони
;               є в шаблоні, після цифри з'являється список наборів (з папки
;               "Набори") — обираєш, про який звіт.
;
; Шаблони лежать у config\reports.txt — їх можна скільки завгодно
; (у меню — перші 10: цифри 1..9 і 0) і з будь-яким текстом: прийняття,
; підвищення, пониження, звільнення, догани, відпустки...
; Редагуються у вкладці "Кадрові звіти" або Блокнотом.
;
; Текст вставляється через буфер обміну, але так, щоб він НЕ потрапив
; в історію Win+V, а старий вміст буфера одразу повертається назад.
; =====================================================================

ReportsFile := ConfigDir "\reports.txt"
HR_MENU_MAX := 10
hrReports := []      ; [{name, text}] — шаблони з reports.txt
hrMenu := Map("gui", 0, "items", [], "win", 0)
hrHotkeyNow := ""    ; зареєстрований зараз хоткей (щоб вимкнути при зміні)

; Шаблон звіту про набір — один раз сам додається в reports.txt.
HR_RECRUIT_NAME := "Звіт про набір"
HR_RECRUIT_TEXT := "1. {sign}`n2. {waves} | {recruit_date}`n3. Прийнято у фракцію: {accepted}{cursor}{shots}"
HR_ACCEPT_HOURS := 2           ; скільки годин від початку набору рахувати прийнятих
HR_RECRUIT_DONE := "звіт.txt"   ; лежить у папці набору = звіт уже вставляли

HR_NEW_TEMPLATE := "1. {cursor}`n2. `n3. `n4. {date}`n5. {sign}"

; ---------------------------------------------------------------------
;                         ФАЙЛ reports.txt
; ---------------------------------------------------------------------
; Формат: заголовок "=== Назва в меню ===", під ним — текст звіту
; (скільки завгодно рядків, порожні рядки всередині зберігаються).
; Рядки, що починаються з ";", — коментарі.
REPORTS_FILE_HEADER := "
(
; =====================================================================
;              LSPD Binder — ШАБЛОНИ ЗВІТІВ ДЛЯ DISCORD
; =====================================================================
; Меню відкривається в Discord клавішею Ctrl + ; (Ctrl + Ж), далі цифра.
; Кожен шаблон починається із заголовка:   === Назва в меню ===
; Під ним — текст, який вставиться (будь-яка кількість рядків).
; Порядок шаблонів = порядок у меню (цифри 1..9, 0 — десятий).
;
; Змінні в тексті:
;   {cursor} — сюди стане курсор після вставки
;   {sign}   — підпис (вкладка "Кадрові звіти" / settings.ini → sign)
;   {link}   — скопійоване посилання на повідомлення Discord
;   {clip}   — будь-який скопійований текст
;   {date} {time} {name} {badge} {dept} {rank} {discord} — як у біндах
;   {waves} {recruit_date} — хвилі й дата набору (меню спитає, якого саме)
;   {accepted} — скільки прийнято за цей набір: біндер рахує, скільки разів
;              вставлено шаблон, чия назва починається з "Прийнято"
;   {shots}  — прикріпити скріни цього набору
; Якщо {link} або {clip} нічого не дали, вони зникають разом із пробілом
; перед ними.
;
; Рядки, що починаються з ";", — коментарі. Після ручної правки:
; вкладка "Загальне" → "Перечитати файли".
; =====================================================================
)"

LoadHrReports() {
    global hrReports
    if !FileExist(ReportsFile)
        CreateReportsFile()
    hrReports := ParseReports(FileExist(ReportsFile) ? FileRead(ReportsFile, "UTF-8") : "")
}

ParseReports(content) {
    list := []
    lines := 0
    Loop Parse, content, "`n", "`r" {
        line := A_LoopField
        if RegExMatch(line, "^\s*;")
            continue
        if RegExMatch(line, "^\s*===\s*(.*?)\s*===\s*$", &m) {
            lines := []
            list.Push({ name: m[1], lines: lines })
            continue
        }
        if IsObject(lines)
            lines.Push(line)
    }
    for r in list {
        ; порожні рядки на початку і в кінці шаблону не рахуються
        while r.lines.Length && Trim(r.lines[1]) = ""
            r.lines.RemoveAt(1)
        while r.lines.Length && Trim(r.lines[r.lines.Length]) = ""
            r.lines.Pop()
        text := ""
        for i, l in r.lines
            text .= (i > 1 ? "`n" : "") l
        r.text := text
        r.DeleteProp("lines")
    }
    return list
}

SerializeReports(list) {
    t := REPORTS_FILE_HEADER "`n"
    for r in list
        t .= "`n=== " Trim(r.name) " ===`n" RegExReplace(r.text, "\R", "`n") "`n"
    return StrReplace(t, "`n", "`r`n")
}

SaveHrReportsFile(list) {
    global hrReports
    tmp := ReportsFile ".tmp"
    try {
        if FileExist(tmp)
            FileDelete(tmp)
        FileAppend(SerializeReports(list), tmp, "UTF-8")
        FileMove(tmp, ReportsFile, 1)
    } catch as e {
        MsgBox("Не вдалося зберегти reports.txt:`n" e.Message, "LSPD Binder", "Icon!")
        return false
    }
    hrReports := ParseReports(FileRead(ReportsFile, "UTF-8"))
    return true
}

; Перший запуск: шаблони за замовчуванням. Якщо в settings.ini лишились
; посади/тексти з попередньої версії (post1..post8, accept_text...) —
; шаблони будуються з них, а старі ключі прибираються з settings.ini.
CreateReportsFile() {
    old(key, def) {
        try return IniRead(SettingsFile, "HrReports", key)
        return def
    }
    defPosts := ["Cadet I", "Cadet II", "Cadet III", "Junior Sergeant"]
    acceptText    := old("accept_text",    "Прийнято на посаду [{num}] {post}")
    acceptReason  := old("accept_reason",  "Прийнято згідно успішної співбесіди")
    promoteText   := old("promote_text",   "Підвищено на посаду [{num}] {post}")
    promoteReason := old("promote_reason", "Згідно підвищення {link}")
    line1 := (old("cursor_to_first_line", "1") = "0") ? "1. " : "1. {cursor}"
    sign := "{sign}"   ; сам підпис лишається в settings.ini

    list := []
    Loop 8 {
        n := A_Index
        post := Trim(old("post" n, n <= defPosts.Length ? defPosts[n] : ""))
        if (post = "")
            continue
        l2 := StrReplace(StrReplace((n = 1) ? acceptText : promoteText, "{num}", n), "{post}", post)
        l3 := StrReplace(StrReplace((n = 1) ? acceptReason : promoteReason, "{num}", n), "{post}", post)
        list.Push({ name: (n = 1 ? "Прийнято" : "Підвищено на " n) " — " post
                  , text: line1 "`n2. " l2 "`n3. " l3 "`n4. {date}`n5. " sign })
    }
    try FileAppend(SerializeReports(list), ReportsFile, "UTF-8")

    ; прибираємо зі settings.ini старі ключі (посади, тексти) разом із коментарями
    try IniRead(SettingsFile, "HrReports", "post1")
    catch
        return
    RewriteSettingsSection("HrReports")
}

; ---------------------------------------------------------------------
;                       ГАРЯЧА КЛАВІША МЕНЮ
; ---------------------------------------------------------------------
; Іменована функція-умова (див. коментар до BindHotkeyCondition).
HrHotkeyCondition(*) {
    app := Trim(Cfg("HrReports.app"))
    return (app = "") ? true : WinActive("ahk_exe " app)
}

ApplyHrReports() {
    global hrHotkeyNow
    LoadHrReports()
    AddRecruitTemplateOnce()
    HotIf(HrHotkeyCondition)
    if (hrHotkeyNow != "")
        try Hotkey(hrHotkeyNow, ToggleHrMenu, "Off")
    hrHotkeyNow := ""
    if CfgBool("HrReports.enabled") {
        key := ResolveTriggerKey(Trim(Cfg("HrReports.hotkey")))
        if (key != "") {
            try {
                Hotkey(key, ToggleHrMenu, "On")
                hrHotkeyNow := key
            } catch as e {
                TrayTip("Клавіша меню звітів [" key "] не розпізнана: " e.Message, "LSPD Binder")
            }
        }
    }
    HotIf()
    if !CfgBool("HrReports.enabled")
        CloseHrMenu()
}

; Для reports.txt з попередніх версій. Видалив шаблон — назад не з'явиться.
; recruit_template: 0 — ще не додавали, 1 — додано без {accepted}, 2 — готово.
AddRecruitTemplateOnce() {
    global hrReports
    AcceptedSince()                      ; починаємо рахувати прийнятих
    ver := SafeInt(Cfg("HrReports.recruit_template"), 0)
    if (ver >= 2)
        return
    list := CloneReports(hrReports)
    found := changed := false
    for r in list
        if NeedsRecruit(r.text) {
            found := true
            if !InStr(r.text, "{accepted}") && InStr(r.text, "Прийнято у фракцію: {cursor}") {
                r.text := StrReplace(r.text, "Прийнято у фракцію: {cursor}", "Прийнято у фракцію: {accepted}{cursor}")
                changed := true
            }
        }
    if !found && (ver = 0) {
        list.Push({ name: HR_RECRUIT_NAME, text: HR_RECRUIT_TEXT })
        changed := true
    }
    if !changed || SaveHrReportsFile(list)
        SetCfg("HrReports.recruit_template", 2)
}

SetHrReports(on) {
    SetCfg("HrReports.enabled", on ? 1 : 0)
    ApplyHrReports()
}

; Людська назва клавіші для підказок: "Ctrl+SC027" → "Ctrl + ; (Ж)".
HrHotkeyLabel() {
    return StrReplace(StrReplace(Cfg("HrReports.hotkey"), "+", " + "), "SC027", "`; (Ж)")
}

; ---------------------------------------------------------------------
;                                МЕНЮ
; ---------------------------------------------------------------------
IsHrMenuOpen() {
    global hrMenu
    return IsObject(hrMenu["gui"])
}

#HotIf IsHrMenuOpen()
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
    RunHrMenuItem(idx = 0 ? 10 : idx)
}
Esc:: CloseHrMenu()
#HotIf

ToggleHrMenu(*) {
    global hrMenu, hrReports
    if IsHrMenuOpen() {
        CloseHrMenu()
        return
    }
    if (hrReports.Length = 0) {
        TrayTip("Немає жодного шаблону. Додай їх у вкладці «Кадрові звіти».", "LSPD Binder")
        return
    }
    items := [], labels := []
    for r in hrReports {
        if (A_Index > HR_MENU_MAX)
            break
        items.Push(r)
        labels.Push(r.name)
    }
    OpenHrMenu(items, labels)
}

OpenHrMenu(items, labels) {
    global hrMenu
    rows := []
    for i, label in labels
        rows.Push("[" (i = 10 ? 0 : i) "] | " label)
    hrMenu["items"] := items
    hrMenu["win"] := WinExist("A")
    ; меню не забирає фокус — вставка піде туди, де ти друкував
    hrMenu["gui"] := ShowChoiceMenu(rows, 235, RunHrMenuItem)
    SetTimer(HrMenuWatchFocus, 100)
}

CloseHrMenu() {
    global hrMenu
    SetTimer(HrMenuWatchFocus, 0)
    if IsObject(hrMenu["gui"]) {
        try hrMenu["gui"].Destroy()
        hrMenu["gui"] := 0
    }
}

; Перейшов в інше вікно — меню закривається само.
HrMenuWatchFocus() {
    global hrMenu
    if !IsHrMenuOpen() || (WinExist("A") != hrMenu["win"])
        CloseHrMenu()
}

RunHrMenuItem(idx) {
    global hrMenu
    if !IsHrMenuOpen() || (idx > hrMenu["items"].Length)
        return
    r := hrMenu["items"][idx]
    CloseHrMenu()
    if r.HasOwnProp("run") {                  ; другий крок: обрали набір
        InsertRecruitReport(r.text, r.run)
        return
    }
    if NeedsRecruit(r.text) {
        OpenRecruitChoice(r.text)
        return
    }
    res := ExpandReport(r.text, A_Clipboard)
    PasteHidden(res.text)
    MoveCaretToMarker(res)
    if RegExMatch(Trim(r.name), "i)^Прийнято")
        LogAccepted()
}

; ---------------------------------------------------------------------
;                       ПІДРАХУНОК ПРИЙНЯТИХ
; ---------------------------------------------------------------------
; settings.ini → [AcceptState]: since — відколи рахуємо, times — коли
; вставляли шаблон "Прийнято..." (через кому, останні 200).
LogAccepted() {
    static last := -60000
    if (A_TickCount - last < 10000)      ; повторна вставка того самого звіту
        return
    last := A_TickCount
    times := AcceptedTimes()
    times.Push(A_Now)
    while (times.Length > 200)
        times.RemoveAt(1)
    s := ""
    for t in times
        s .= (s != "" ? "," : "") t
    WriteStateSection("AcceptState", "since=" AcceptedSince() "`ntimes=" s)
}

AcceptedTimes() {
    s := ReadState("AcceptState", "times")
    return (s = "") ? [] : StrSplit(s, ",")
}

AcceptedSince() {
    s := ReadState("AcceptState", "since")
    if (s = "") {
        s := A_Now
        WriteStateSection("AcceptState", "since=" s "`ntimes=")
    }
    return s
}

; Прийняті від початку набору до початку наступного, але не довше HR_ACCEPT_HOURS.
; "" — набір почався раніше, ніж біндер навчився рахувати.
CountAccepted(start, nextStart := "") {
    if (DateDiff(start, AcceptedSince(), "Seconds") < 0)
        return ""
    till := DateAdd(start, HR_ACCEPT_HOURS, "Hours")
    if (nextStart != "") && (DateDiff(nextStart, till, "Seconds") < 0)
        till := nextStart
    n := 0
    for t in AcceptedTimes()
        if (DateDiff(t, start, "Seconds") >= 0) && (DateDiff(t, till, "Seconds") < 0)
            n += 1
    return n
}

; ---------------------------------------------------------------------
;                         ЗВІТ ПРО НАБІР
; ---------------------------------------------------------------------
NeedsRecruit(tpl) {
    return InStr(tpl, "{waves}") || InStr(tpl, "{recruit_date}")
        || InStr(tpl, "{accepted}") || InStr(tpl, "{shots}")
}

; Останні набори з папки "Набори", найновіший — перший:
; [{start, folder, files, accepted, done}]
RecentRecruits(limit := HR_MENU_MAX) {
    names := ""
    Loop Files, RecruitShotsDir() "\*", "D"
        if RegExMatch(A_LoopFileName, "^\d{4}-\d\d-\d\d \d\d-\d\d$")
            names .= (names != "" ? "`n" : "") A_LoopFileName
    list := []
    if (names = "")
        return list
    for name in StrSplit(Sort(names, "R"), "`n") {
        if (A_Index > limit)
            break
        folder := RecruitShotsDir() "\" name
        files := ""
        Loop Files, folder "\*.png"
            files .= (files != "" ? "`n" : "") A_LoopFileFullPath
        start := RegExReplace(name, "\D") "00"
        list.Push({ start: start, folder: folder
                  , accepted: CountAccepted(start, list.Length ? list[list.Length].start : "")
                  , files: files = "" ? [] : StrSplit(Sort(files), "`n")
                  , done: FileExist(folder "\" HR_RECRUIT_DONE) != "" })
    }
    return list
}

OpenRecruitChoice(tpl) {
    runs := RecentRecruits()
    if !runs.Length {
        TrayTip("У папці «Набори» ще немає жодного набору.", "LSPD Binder")
        return
    }
    items := [], labels := []
    for run in runs {
        items.Push({ text: tpl, run: run })
        labels.Push(FormatTime(run.start, "dd.MM") " — " RecruitWavesText(run.start)
                  . "  (скрінів: " run.files.Length (run.accepted != "" ? ", прийнято: " run.accepted : "") ")" (run.done ? "  ✔" : ""))
    }
    OpenHrMenu(items, labels)
}

; Вставляє текст і прикріплює скріни. Надсилаєш сам — Enter не тиснеться.
InsertRecruitReport(tpl, run) {
    win := WinExist("A")
    res := ExpandReport(tpl, A_Clipboard, , run)
    saved := ClipboardAll()
    try {
        if !SetClipboardHidden(res.text)
            return
        Send("^v")
        Sleep(300)
        MoveCaretToMarker(res)
        if InStr(tpl, "{shots}") && run.files.Length {
            if (WinExist("A") != win) || !SetClipboardFiles(run.files) {
                TrayTip("Скріни не прикріпились — вони в папці набору.", "LSPD Binder")
                return
            }
            Send("^v")
            Sleep(800)                   ; Discord має встигнути забрати список файлів
        }
        try FileOpen(run.folder "\" HR_RECRUIT_DONE, "w", "UTF-8").Write(res.text)
    } finally
        A_Clipboard := saved
}

; ---------------------------------------------------------------------
;                       ПІДСТАНОВКА ЗМІННИХ
; ---------------------------------------------------------------------
; Повертає {text, before, after}: before/after — кількість символів до і
; після місця {cursor} (0/0, якщо маркера немає).
; sign — щоб вкладка могла показати перегляд ще не збереженого підпису.
; run — набір для {waves} {recruit_date} (див. RecentRecruits).
ExpandReport(tpl, clip := "", sign := "", run := 0) {
    if (sign = "")
        sign := Cfg("HrReports.sign")
    clip := Trim(clip)
    link := RegExMatch(clip, "^https://(\w+\.)?discord(app)?\.com/channels/\S+$") ? clip : ""

    t := StrReplace(tpl, "{sign}", sign)
    t := (link = "") ? RegExReplace(t, "[ \t]*\{link\}") : StrReplace(t, "{link}", link)
    t := (clip = "") ? RegExReplace(t, "[ \t]*\{clip\}") : StrReplace(t, "{clip}", clip)
    if IsObject(run) {
        t := StrReplace(t, "{waves}", RecruitWavesText(run.start))
        t := StrReplace(t, "{recruit_date}", FormatTime(run.start, "dd.MM.yyyy"))
        t := StrReplace(t, "{accepted}", run.accepted)
    }
    t := StrReplace(t, "{shots}")      ; скріни прикріплюються окремо
    t := ExpandVars(t)
    t := RegExReplace(t, "\R", "`r`n")

    pos := InStr(t, "{cursor}")
    t := StrReplace(t, "{cursor}")     ; прибираємо всі маркери
    res := { text: t, before: 0, after: 0, hasCursor: pos > 0 }
    if pos {
        ; рахуємо символи так, як по них ходить курсор (\X: \r\n і емодзі — один крок)
        RegExReplace(SubStr(t, 1, pos - 1), "s)\X", "", &nb)
        RegExReplace(SubStr(t, pos), "s)\X", "", &na)
        res.before := nb, res.after := na
    }
    return res
}

; Після вставки курсор стоїть у кінці тексту. Ставимо його на {cursor}
; найкоротшим шляхом: стрілками вліво від кінця або від початку тексту.
MoveCaretToMarker(res) {
    if !res.hasCursor
        return
    if (res.after = 0)
        return
    if (res.after <= res.before + 1)
        Send("{Left " res.after "}")
    else
        Send("^{Home}" (res.before ? "{Right " res.before "}" : ""))
}

; ---------------------------------------------------------------------
;          ВСТАВКА ЧЕРЕЗ Ctrl+V З ПОВЕРНЕННЯМ СТАРОГО БУФЕРА
; ---------------------------------------------------------------------
PasteHidden(text) {
    saved := ClipboardAll()          ; запам'ятовуємо все, що зараз у буфері
    if !SetClipboardHidden(text)
        return
    Send("^v")
    Sleep(300)                       ; даємо програмі час забрати текст
    A_Clipboard := saved             ; повертаємо старий буфер
}

; Кладе текст у буфер з позначками "не зберігати в історію Win+V
; і не синхронізувати між пристроями".
SetClipboardHidden(text) {
    if !ClipboardBegin()
        return false

    size := (StrLen(text) + 1) * 2
    hMem := DllCall("GlobalAlloc", "UInt", 0x42, "UPtr", size, "Ptr")
    StrPut(text, DllCall("GlobalLock", "Ptr", hMem, "Ptr"), "UTF-16")
    DllCall("GlobalUnlock", "Ptr", hMem)
    DllCall("SetClipboardData", "UInt", 13, "Ptr", hMem)   ; 13 = CF_UNICODETEXT
    ClipboardEndHidden()
    return true
}

; Кладе в буфер файли — як "Копіювати" у Провіднику (CF_HDROP).
SetClipboardFiles(files) {
    if !ClipboardBegin()
        return false
    chars := 1                       ; список закінчується ще одним нулем
    for f in files
        chars += StrLen(f) + 1
    hMem := DllCall("GlobalAlloc", "UInt", 0x42, "UPtr", 20 + chars * 2, "Ptr")
    p := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
    NumPut("UInt", 20, p)            ; DROPFILES.pFiles — де починається список
    NumPut("UInt", 1, p, 16)         ; DROPFILES.fWide — UTF-16
    pos := p + 20
    for f in files
        pos += StrPut(f, pos, "UTF-16")
    DllCall("GlobalUnlock", "Ptr", hMem)
    DllCall("SetClipboardData", "UInt", 15, "Ptr", hMem)   ; 15 = CF_HDROP
    ClipboardEndHidden()
    return true
}

ClipboardBegin() {
    Loop 10 {                        ; буфер може бути зайнятий іншою програмою
        if DllCall("OpenClipboard", "Ptr", A_ScriptHwnd) {
            DllCall("EmptyClipboard")
            return true
        }
        Sleep(20)
    }
    return false
}

ClipboardEndHidden() {
    for name in ["ExcludeClipboardContentFromMonitorProcessing"
               , "CanIncludeInClipboardHistory"
               , "CanUploadToCloudClipboard"] {
        fmt := DllCall("RegisterClipboardFormat", "Str", name, "UInt")
        h   := DllCall("GlobalAlloc", "UInt", 0x42, "UPtr", 4, "Ptr")  ; DWORD 0 = "ні"
        DllCall("SetClipboardData", "UInt", fmt, "Ptr", h)
    }
    DllCall("CloseClipboard")
}

; =====================================================================
;                       ВКЛАДКА "КАДРОВІ ЗВІТИ"
; =====================================================================
; Зліва — список шаблонів (порядок = цифри в меню), справа — назва і текст
; вибраного шаблону та перегляд. Зміни потрапляють у reports.txt після
; натискання "Зберегти".
BuildHrReportsPage(g) {
    global mainWin, hrReports
    ctrls := []
    items := CloneReports(hrReports)
    sel := 0
    loading := false

    row := AddCheckRow(g, 16, 114, 330, "Меню звітів у Discord"
        , CfgBool("HrReports.enabled"), (v) => SetHrReports(v))
    ctrls.Push(row["cb"], row["lbl"])
    mainWin["checks"]["hr"] := row["cb"]
    g.SetFont("s9 c777777", "Segoe UI")
    hint := g.Add("Text", "x38 y136 w420 h18", "")
    ctrls.Push(hint)

    ; --- список шаблонів ---
    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x16 y164 w250", "Шаблони (порядок = цифра)"))
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")
    lb := g.Add("ListBox", "x16 y188 w250 h224 Background222222 cAFAFAF 0x100")  ; LBS_NOINTEGRALHEIGHT
    DllCall("uxtheme\SetWindowTheme", "Ptr", lb.Hwnd, "Str", "DarkMode_Explorer", "Ptr", 0)
    ctrls.Push(lb)
    ctrls.Push(AddBtn(g, "x16 y418 w72 h28",  "➕ Новий",  (*) => AddItem()))
    ctrls.Push(AddBtn(g, "x92 y418 w94 h28",  "🗑 Видалити", (*) => DeleteItem()))
    ctrls.Push(AddBtn(g, "x190 y418 w36 h28", "▲", (*) => MoveItem(-1)))
    ctrls.Push(AddBtn(g, "x230 y418 w36 h28", "▼", (*) => MoveItem(1)))

    ; --- редагування вибраного ---
    ctrls.Push(g.Add("Text", "x284 y164 w200", "Назва в меню"))
    eName := g.Add("Edit", "x284 y186 w300 h24 Background333333 cAFAFAF")
    ctrls.Push(eName)
    ctrls.Push(g.Add("Text", "x284 y218 w200", "Текст звіту"))
    eText := g.Add("Edit", "x284 y240 w300 h172 Multi WantReturn VScroll Background333333 cAFAFAF")
    DllCall("uxtheme\SetWindowTheme", "Ptr", eText.Hwnd, "Str", "DarkMode_Explorer", "Ptr", 0)
    ctrls.Push(eText)
    g.SetFont("s9 c777777", "Segoe UI")
    ctrls.Push(g.Add("Text", "x284 y413 w550 h46",
        "{cursor} — курсор · {sign} — підпис · {link} — посилання на повідомлення`n"
        . "{clip} — буфер · {date} {time} {name} {badge} {rank}... — як у біндах`n"
        . "Набір: {waves} — хвилі · {recruit_date} — дата · {accepted} — прийнято · {shots} — скріни"))
    g.SetFont("s10 cAFAFAF", "Segoe UI")

    ; --- перегляд ---
    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x600 y164 w234", "Перегляд"))
    g.SetFont("s9 Norm c777777", "Segoe UI")
    ctrls.Push(g.Add("Text", "x600 y186 w234", "як вставиться (▌ — курсор):"))
    g.SetFont("s9 Norm cAFAFAF", "Consolas")
    preview := g.Add("Text", "x600 y206 w234 h206", "")
    ctrls.Push(preview)

    ; --- підпис і збереження ---
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x16 y463 w110", "Підпис {sign}"))
    eSign := g.Add("Edit", "x126 y460 w458 h24 Background333333 cAFAFAF", Cfg("HrReports.sign"))
    ctrls.Push(eSign)
    status := g.Add("Text", "x146 y497 w300 c6FBF73", "")
    btnSave := AddBtn(g, "x16 y490 w120 h30", "💾 Зберегти", (*) => Save())
    ctrls.Push(btnSave, status)

    ; ---------------- логіка ----------------
    ; Перемальовує список. reselect=false — лише оновити підписи (коли
    ; друкуєш назву), не чіпаючи поля, щоб курсор у них не стрибав.
    FillList(choose := 0, reselect := true) {
        lb.Delete()
        names := []
        for i, r in items
            names.Push((i <= HR_MENU_MAX ? (i = 10 ? 0 : i) ". " : "—  ") r.name)
        lb.Add(names)
        if !reselect {
            if sel
                lb.Choose(sel)
            return
        }
        Select(items.Length ? Max(1, Min(choose ? choose : sel, items.Length)) : 0)
    }

    Select(i) {
        sel := i
        loading := true
        if (i > 0) {
            lb.Choose(i)
            eName.Value := items[i].name
            eText.Value := items[i].text
        } else {
            eName.Value := ""
            eText.Value := ""
        }
        eName.Enabled := eText.Enabled := (i > 0)
        loading := false
        UpdatePreview()
    }

    UpdatePreview(*) {
        hint.Value := (Trim(Cfg("HrReports.app")) != "" ? "У " Cfg("HrReports.app") ": " : "У будь-якій програмі: ")
                    . HrHotkeyLabel() ", далі цифра"
        if (sel = 0) {
            preview.Value := ""
            return
        }
        run := 0
        if NeedsRecruit(eText.Value) {
            runs := RecentRecruits(1)
            run := runs.Length ? runs[1] : { start: FormatTime(, "yyyyMMdd") "210000", accepted: 0 }
        }
        res := ExpandReport(eText.Value, "https://discord.com/channels/…", Trim(eSign.Value) != "" ? eSign.Value : " ", run)
        t := res.text
        if res.hasCursor
            t := InsertAtGrapheme(t, res.before, "▌")
        if InStr(eText.Value, "{shots}")
            t .= "`r`n`r`n[+ скріни набору]"
        preview.Value := StrReplace(t, "`r`n", "`n")
    }

    OnName(*) {
        if loading || !sel
            return
        items[sel].name := eName.Value
        FillList(0, false)
    }
    OnText(*) {
        if loading || !sel
            return
        items[sel].text := eText.Value
        UpdatePreview()
    }
    OnSelect(*) {
        if !loading && lb.Value
            Select(lb.Value)
    }

    AddItem() {
        items.Push({ name: "Новий звіт", text: HR_NEW_TEMPLATE })
        FillList(items.Length)
        eName.Focus()
        SendMessage(0xB1, 0, -1, eName)   ; EM_SETSEL — виділити назву
    }
    DeleteItem() {
        if !sel
            return
        items.RemoveAt(sel)
        FillList(Min(sel, items.Length))
    }
    MoveItem(dir) {
        j := sel + dir
        if !sel || j < 1 || j > items.Length
            return
        tmp := items[sel], items[sel] := items[j], items[j] := tmp
        FillList(j)
    }

    Save() {
        for r in items
            if (Trim(r.name) = "")
                r.name := "Без назви"
        SetCfg("HrReports.sign", Trim(eSign.Value))
        if SaveHrReportsFile(items) {
            status.Value := "✔ Збережено" (items.Length > HR_MENU_MAX ? " (у меню — перші " HR_MENU_MAX ")" : "")
            SetTimer(() => (status.Value := ""), -3000)
            FillList()
        }
    }

    Refresh() {
        row["cb"].Value := CfgBool("HrReports.enabled")
        eSign.Value := Cfg("HrReports.sign")
        items := CloneReports(hrReports)
        FillList(1)
    }

    Resize(w, h) {
        btnSave.Move(, h - 50)
        status.Move(, h - 43)
    }

    lb.OnEvent("Change", OnSelect)
    eName.OnEvent("Change", OnName)
    eText.OnEvent("Change", OnText)
    eSign.OnEvent("Change", UpdatePreview)
    FillList(1)

    return Map("ctrls", ctrls, "refresh", Refresh, "resize", Resize
             , "subtitle", "Шаблони звітів для Discord: прийняття, підвищення, звільнення — будь-що.")
}

CloneReports(list) {
    out := []
    for r in list
        out.Push({ name: r.name, text: r.text })
    return out
}

; Вставляє mark перед n-м символом (рахуючи як курсор: \X).
InsertAtGrapheme(t, n, mark) {
    if (n <= 0)
        return mark t
    RegExMatch(t, "s)^(?:\X){" n "}", &m)
    return IsObject(m) ? m[0] mark SubStr(t, m.Len[0] + 1) : t mark
}
