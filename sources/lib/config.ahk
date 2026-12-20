; =====================================================================
;   config.ahk — де лежать файли користувача і як їх читати/писати.
; =====================================================================
; Усе, що налаштовує користувач, лежить у папці config\ поруч із exe:
;   config\binds.txt     — бінди (дії та картинки), простий текстовий формат
;   config\settings.ini  — профіль, загальні опції, модулі (з коментарями),
;                          а в кінці — стан, який має пережити перезапуск чи
;                          краш: активні набори й таймери ([RecruitState],
;                          [TimerState]; пише біндер сам)
;   config\cache\        — завантажені картинки для біндів-картинок
;
; settings.ini зберігається в UTF-16: тільки так стандартні Windows-функції
; IniRead/IniWrite правильно працюють з кирилицею. Блокнот відкриває такий
; файл без проблем. IniWrite змінює лише рядок зі значенням — коментарі
; у файлі лишаються на місці.
;
; ЯК ДОДАТИ НОВЕ НАЛАШТУВАННЯ:
;   допиши ключ у SETTINGS_SCHEMA нижче (секція, назва, значення за
;   замовчуванням, коментар). Біндер сам допише його в settings.ini
;   користувача при наступному запуску. Читати: Cfg("Секція.ключ").
; =====================================================================

ConfigDir    := A_ScriptDir "\config"
BindsFile    := ConfigDir "\binds.txt"
SettingsFile := ConfigDir "\settings.ini"
CacheDir     := ConfigDir "\cache"
Settings     := Map()     ; "Секція.ключ" → значення (рядок)

; Опис усіх налаштувань: з нього створюється settings.ini з коментарями,
; і звідси ж беруться значення за замовчуванням.
SETTINGS_SCHEMA := [
    { section: "Profile",
      title: "ПРОФІЛЬ — дані твого персонажа",
      intro: [
        "Ці значення підставляються в бінди замість {змінних}.",
        "Наприклад, TEXT " Chr(34) "/do Жетон: [LSPD | {dept} | {name} | {badge}]." Chr(34),
        "у грі стане " Chr(34) "/do Жетон: [LSPD | HRD | Zane Aura | 2500]." Chr(34) ".",
        "Ще є {date} — сьогоднішня дата (дд.мм.рррр) і {time} — час (гг:хх)."
      ],
      keys: [
        { key: "name",       def: "", note: "Ім'я та прізвище персонажа. У біндах: {name}" },
        { key: "badge",      def: "", note: "Номер жетона. У біндах: {badge}" },
        { key: "dept",       def: "", note: "Відділ (HRD, PD, SWAT...). У біндах: {dept}" },
        { key: "rank",       def: "", note: "Посада / звання. У біндах: {rank}" },
        { key: "discord_id", def: "", note: "Discord ID (лише цифри) для підпису у звітах. У біндах: {discord}`n"
                                          . "Де взяти: Discord → Налаштування → Розширені → Режим розробника,`n"
                                          . "потім ПКМ по своєму профілю → " Chr(34) "Копіювати ID користувача" Chr(34) "." }
      ] },
    { section: "General",
      title: "ЗАГАЛЬНЕ",
      intro: [ "1 = увімкнено, 0 = вимкнено." ],
      keys: [
        { key: "bodycam_reminder", def: "1", note: "Блимаючий напис " Chr(34) "ВДЯГНИ БОДІ-КАМЕРУ" Chr(34) " на початку робочої зміни (Quant RP, 1920x1080)" },
        { key: "armor_watch",      def: "1", note: "Рамка навколо рядка бронежилета (над мінімапою), коли він нижче armor_min. Без звуку, 1920x1080" },
        { key: "armor_min",        def: "80", note: "Поріг бронежилета (1–100): нижче цього значення рядок підсвічується. Також змінюється у вкладці " Chr(34) "Загальне" Chr(34) },
        { key: "armor_hotkey",     def: "", note: "Клавіша, щоб у грі вмикати/вимикати підсвічування броніка (формат binds.txt: F10, Ctrl+B...). Порожньо = немає" },
        { key: "binds_gta_only",   def: "0", note: "1 = бінди й клавіша таймерів спрацьовують лише коли GTA (GTA5.exe) у фокусі;`n"
                                             . "в інших вікнах (Discord, браузер...) ці клавіші працюють як звичайні" },
        { key: "timer_hotkey",     def: "F11", note: "Клавіша таймерів (крок TIMER у біндах): таймер на нулі — прибрати; після таймера чекають`n"
                                               . "кроки бінда — далі (будь-коли); інакше — меню. Shift + ця клавіша — стоп (один таймер)`n"
                                               . "або меню (кілька). Перехоплюється лише коли є таймер. Формат binds.txt, порожньо = немає" },
        { key: "timer_sound",      def: "0", note: "1 = пискнути, коли таймер дійшов до нуля" },
        { key: "bg_sound",         def: "1", note: "1 = тихий звук кожні кілька секунд, поки GTA не у фокусі (Alt+Tab), а таймер дійшов до нуля`n"
                                             . "або настав час етапу набору. Повернувся в гру — звук припиняється" },
        { key: "timer_x",          def: "", note: "Позиція стовпчика таймерів у пікселях (порожньо = праворуч, під плашкою набору)" },
        { key: "timer_y",          def: "", note: "" },
        { key: "open_on_start",    def: "1", note: "Відкривати вікно біндера одразу після запуску" },
        { key: "quotes",           def: "1", note: "«Ялинки»: права Alt + Б (кома) → «,  права Alt + Ю (крапка) → ». Працює в усіх програмах" }
      ] },
    { section: "HrReports",
      title: "ЗВІТИ ДЛЯ DISCORD — меню шаблонів",
      intro: [
        "У Discord натискаєш гарячу клавішу → меню твоїх шаблонів → цифра (1..9, 0 — десятий).",
        "Самі шаблони (назва + текст) лежать окремо — у config\reports.txt, там же опис змінних.",
        "Редагувати зручніше у вкладці " Chr(34) "Кадрові звіти" Chr(34) "."
      ],
      keys: [
        { key: "enabled", def: "1", note: "1 = меню працює, 0 = вимкнено" },
        { key: "hotkey",  def: "Ctrl+SC027", note: "Клавіша меню. SC027 — клавіша " Chr(34) ";" Chr(34) " (на укр. розкладці " Chr(34) "Ж" Chr(34) "), працює на будь-якій розкладці.`n"
                                             . "Формат як у binds.txt: Ctrl+F1, Alt+Q, Ctrl+Shift+R..." },
        { key: "app",     def: "Discord.exe", note: "Меню відкривається лише коли активна ця програма (порожньо = у будь-якій)" },
        { key: "sign",    def: "<@{discord}> | {name} | {badge}", note: "Підпис — підставляється в шаблони замість {sign}. <@ID> у Discord стає згадкою тебе.`n"
                                                                   . "Можна писати змінні профілю: {discord} {name} {badge} {dept} {rank}" },
        { key: "recruit_template", def: "0", note: "Службове: 2 = шаблон " Chr(34) "Звіт про набір" Chr(34) " уже додано в reports.txt" }
      ] },
    { section: "Recruitment",
      title: "НАБІР — режим набору через державну хвилю (вкладка " Chr(34) "Набір" Chr(34) ")",
      intro: [
        "Тексти етапів (/d, /gov, текст для Discord) — окремо, у config\recruitment.txt.",
        "Клавіші — у форматі binds.txt: F9, Shift+F9, Ctrl+F9, Alt+N..."
      ],
      keys: [
        { key: "hotkey",         def: "F9",       note: "Виконати поточний етап (якщо ще рано — натиснути двічі)" },
        { key: "skip_hotkey",    def: "Shift+F9", note: "Пропустити поточний етап" },
        { key: "stop_hotkey",    def: "Ctrl+F9",  note: "Зупинити набір (натиснути двічі)" },
        { key: "app",            def: "GTA5.exe", note: "Клавіші й плашка працюють лише коли активна ця програма (порожньо = завжди)" },
        { key: "requirements",   def: "без судимостей, паспорт, водійське посвідчення, ліцензія на зброю, мед. карта класу B.",
                                 note: "Вимоги до кандидатів — підставляються в тексти замість {req}" },
        { key: "chat_limit",     def: "170", note: "Скільки символів влазить у чат гри (разом із /gov). Довші тексти біндер не дасть запустити" },
        { key: "request_before", def: "65", note: "За скільки хвилин до початку — перевірка хвилі (запит у рацію)" },
        { key: "occupy_before",  def: "60", note: "За скільки хвилин до початку — зайняти хвилю (і написати в Discord)" },
        { key: "screenshots",    def: "1",  note: "1 = скрін після кожного /gov (крок SCREENSHOT у recruitment.txt)" },
        { key: "screenshots_dir", def: "", note: "Куди класти скріни (порожньо = папка " Chr(34) "Набори" Chr(34) " поруч із біндером)" },
        { key: "sound",          def: "1",  note: "1 = пискнути, коли настав час етапу" },
        { key: "overlay_x",      def: "",   note: "Позиція плашки на екрані в пікселях (порожньо = праворуч)" },
        { key: "overlay_y",      def: "",   note: "" }
      ] }
]

; ---------------------------------------------------------------------
;                 ПІДГОТОВКА ПАПКИ config ПРИ ЗАПУСКУ
; ---------------------------------------------------------------------
InitConfig() {
    try {
        DirCreate(ConfigDir)
        DirCreate(CacheDir)
    } catch as e {
        MsgBox("Не вдалося створити папку config:`n" e.Message, "LSPD Binder", "Icon!")
        ExitApp()
    }
    MigrateOldLayout()

    if !FileExist(SettingsFile) {
        try FileAppend(BuildSettingsIni(), SettingsFile, "UTF-16")
        catch as e {
            MsgBox("Не вдалося створити settings.ini:`n" e.Message, "LSPD Binder", "Icon!")
            ExitApp()
        }
    } else {
        AddMissingSettings()
    }
    EnsureStateSection("RecruitState", "активні набори (щоб продовжити після перезапуску чи крашу)")
    EnsureStateSection("TimerState", "таймери з біндів (щоб пережили перезапуск чи краш)")
    EnsureStateSection("AcceptState", "коли вставляли звіт «Прийнято...» (для підрахунку у звіті про набір)")
    LoadSettings()
}

; ---------------------------------------------------------------------
;          СТАН У settings.ini (набори, таймери) — пише біндер сам
; ---------------------------------------------------------------------
; Секції стану стоять у кінці файлу, з короткою шапкою. Вміст секції
; переписується цілком через IniWrite(пари, файл, секція) — шапка лишається.
EnsureStateSection(name, what) {
    try {
        IniRead(SettingsFile, name)
        return
    }
    t := "`n; ---------------------------------------------------------------------`n"
       . "; СТАН: " what "`n"
       . "; Пише біндер сам, руками не правити.`n"
       . "; ---------------------------------------------------------------------`n"
       . "[" name "]`ncount=0`n"
    try FileAppend(StrReplace(t, "`n", "`r`n"), SettingsFile, "UTF-16")
}

; pairs — "ключ=значення`n..." (порожньо = скинути). Записує секцію цілком.
WriteStateSection(name, pairs) {
    if (pairs = "")
        pairs := "count=0"
    try IniWrite(RTrim(pairs, "`n"), SettingsFile, name)
}

ReadState(name, key, def := "") {
    try return IniRead(SettingsFile, name, key, def)
    return def
}

; Старі версії тримали Binds.txt і cache_*.png прямо біля exe.
; Переносимо їх у config\ (старий Binds.txt лишається копією Binds.old.txt).
MigrateOldLayout() {
    oldBinds := A_ScriptDir "\Binds.txt"
    if FileExist(oldBinds) && !FileExist(BindsFile) {
        try {
            FileCopy(oldBinds, BindsFile)
            FileMove(oldBinds, ConfigDir "\Binds.old.txt", 1)
            TrayTip("Бінди перенесено в папку config\binds.txt.`nСтарий файл збережено як config\Binds.old.txt.", "LSPD Binder оновлено")
        }
    }
    Loop Files, A_ScriptDir "\cache_*.png"
        try FileMove(A_LoopFileFullPath, CacheDir "\" A_LoopFileName, 1)
}

; ---------------------------------------------------------------------
;                       ЧИТАННЯ / ЗАПИС ЗНАЧЕНЬ
; ---------------------------------------------------------------------
LoadSettings() {
    global Settings
    Settings := Map()
    for sec in SETTINGS_SCHEMA {
        for k in sec.keys {
            try v := IniRead(SettingsFile, sec.section, k.key)
            catch
                v := k.def
            Settings[sec.section "." k.key] := v
        }
    }
}

; Cfg("Profile.name") → значення налаштування (рядок).
Cfg(id) {
    global Settings
    return Settings.Has(id) ? Settings[id] : ""
}

; Те саме, але як 1/0 для галочок.
CfgBool(id) {
    v := Trim(Cfg(id))
    return (v != "" && v != "0") ? 1 : 0
}

; Записує значення і в пам'ять, і в settings.ini (коментарі не чіпаються).
SetCfg(id, value) {
    global Settings
    p := StrSplit(id, ".", , 2)
    value := String(value)
    Settings[id] := value
    try IniWrite(value, SettingsFile, p[1], p[2])
    catch as e
        TrayTip("Не вдалося зберегти " id ": " e.Message, "LSPD Binder")
}

; ---------------------------------------------------------------------
;                 ПІДСТАНОВКА {змінних} У ТЕКСТ БІНДІВ
; ---------------------------------------------------------------------
ExpandVars(text) {
    if !InStr(text, "{")
        return text
    static pairs := [["{name}", "Profile.name"], ["{badge}", "Profile.badge"], ["{dept}", "Profile.dept"]
                   , ["{rank}", "Profile.rank"], ["{discord}", "Profile.discord_id"]]
    for pair in pairs
        if InStr(text, pair[1])
            text := StrReplace(text, pair[1], Cfg(pair[2]))
    if InStr(text, "{date}")
        text := StrReplace(text, "{date}", FormatTime(, "dd.MM.yyyy"))
    if InStr(text, "{time}")
        text := StrReplace(text, "{time}", FormatTime(, "HH:mm"))
    if InStr(text, "{timesec}")
        text := StrReplace(text, "{timesec}", FormatTime(, "HH:mm:ss"))
    if InStr(text, "{datetime}")
        text := StrReplace(text, "{datetime}", FormatTime(, "dd.MM.yyyy HH:mm"))
    if InStr(text, "{weekday}") {
        static days := ["неділя", "понеділок", "вівторок", "середа", "четвер", "п'ятниця", "субота"]
        text := StrReplace(text, "{weekday}", days[A_WDay])
    }
    return text
}

; ---------------------------------------------------------------------
;              ГЕНЕРАЦІЯ settings.ini З КОМЕНТАРЯМИ
; ---------------------------------------------------------------------
BuildSettingsIni() {
    t := "
    (
; =====================================================================
;                    LSPD Binder — НАЛАШТУВАННЯ
; =====================================================================
; Цей файл можна правити у вікні біндера або вручну (Блокнотом).
; Рядки, що починаються з ";", — коментарі, біндер їх не читає.
; Формат рядка:  назва=значення
; Після ручної правки: вікно біндера → вкладка "Загальне" →
; "Перечитати файли" (або ПКМ по іконці в треї → "Перезавантажити").
; Самі бінди (дії й картинки) лежать окремо — у binds.txt поруч.
; =====================================================================

    )"
    for sec in SETTINGS_SCHEMA
        t .= BuildSettingsSection(sec)
    return t
}

; values — (необов'язково) Map "ключ" → значення; інакше значення за замовчуванням.
BuildSettingsSection(sec, values := 0) {
    t := "`n; ---------------------------------------------------------------------`n"
    t .= "; " sec.title "`n"
    for line in sec.intro
        t .= "; " line "`n"
    t .= "; ---------------------------------------------------------------------`n"
    t .= "[" sec.section "]`n"
    for k in sec.keys {
        if (k.note != "")
            for line in StrSplit(k.note, "`n")
                t .= "; " line "`n"
        t .= k.key "=" ((values && values.Has(k.key)) ? values[k.key] : k.def) "`n"
    }
    return t
}

; Переписує секцію settings.ini начисто за SETTINGS_SCHEMA (з актуальними
; коментарями), зберігаючи поточні значення. Потрібно, коли нова версія
; прибрала чи перейменувала ключі — щоб у файлі не лишалось застарілих
; рядків і коментарів до них.
RewriteSettingsSection(name) {
    sec := 0
    for s in SETTINGS_SCHEMA
        if (s.section = name)
            sec := s
    if !sec || !FileExist(SettingsFile)
        return
    values := Map()
    for k in sec.keys
        try values[k.key] := IniRead(SettingsFile, name, k.key)

    lines := StrSplit(StrReplace(FileRead(SettingsFile, "UTF-16"), "`r`n", "`n"), "`n")
    start := 0
    for i, l in lines
        if (Trim(l) = "[" name "]") {
            start := i
            break
        }
    if !start
        return
    ; кінець секції — наступна [секція] (без її шапки-коментаря) або кінець файлу
    stop := lines.Length + 1
    Loop lines.Length - start
        if RegExMatch(lines[start + A_Index], "^\s*\[") {
            stop := start + A_Index
            while (stop - 1 > start) && RegExMatch(lines[stop - 1], "^\s*(;|$)")
                stop--
            break
        }
    ; початок — разом із шапкою-коментарем над [секцією]
    while (start > 1) && RegExMatch(lines[start - 1], "^\s*;")
        start--

    out := ""
    for i, l in lines
        if (i < start)
            out .= l "`n"
    out := RTrim(out, "`n") "`n" BuildSettingsSection(sec, values)
    for i, l in lines
        if (i >= stop)
            out .= l "`n"
    out := RTrim(out, "`n") "`n"
    try {
        FileDelete(SettingsFile)
        FileAppend(StrReplace(out, "`n", "`r`n"), SettingsFile, "UTF-16")
    }
}

; Нова версія біндера могла додати налаштування, яких ще немає у файлі
; користувача. Цілу відсутню секцію дописуємо разом з коментарями,
; окремий відсутній ключ — через IniWrite (у кінець своєї секції).
AddMissingSettings() {
    for sec in SETTINGS_SCHEMA {
        try {
            existing := IniRead(SettingsFile, sec.section)
        } catch {
            existing := ""
        }
        if (existing = "") {
            try FileAppend(BuildSettingsSection(sec), SettingsFile, "UTF-16")
            continue
        }
        for k in sec.keys {
            try IniRead(SettingsFile, sec.section, k.key)
            catch
                try IniWrite(k.def, SettingsFile, sec.section, k.key)
        }
    }
}
