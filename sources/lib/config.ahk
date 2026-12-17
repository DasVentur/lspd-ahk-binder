; =====================================================================
;   config.ahk — де лежать файли користувача і як їх читати/писати.
; =====================================================================
; Усе, що налаштовує користувач, лежить у папці config\ поруч із exe:
;   config\binds.txt     — бінди (дії та картинки), простий текстовий формат
;   config\settings.ini  — профіль, загальні опції, модулі (з коментарями)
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
        { key: "open_on_start",    def: "1", note: "Відкривати вікно біндера одразу після запуску" }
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
    LoadSettings()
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

BuildSettingsSection(sec) {
    t := "`n; ---------------------------------------------------------------------`n"
    t .= "; " sec.title "`n"
    for line in sec.intro
        t .= "; " line "`n"
    t .= "; ---------------------------------------------------------------------`n"
    t .= "[" sec.section "]`n"
    for k in sec.keys {
        for line in StrSplit(k.note, "`n")
            t .= "; " line "`n"
        t .= k.key "=" k.def "`n"
    }
    return t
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
