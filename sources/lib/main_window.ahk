; =====================================================================
;   main_window.ahk — головне вікно біндера з вкладками.
; =====================================================================
; Вкладки перемикаються кнопками під заголовком. Кожна вкладка — це набір
; контролів, які показуються/ховаються. Опис вкладки (Map):
;   "ctrls"    — масив контролів вкладки
;   "subtitle" — підзаголовок під назвою біндера
;   "resize"   — (необов'язково) функція (w, h) для зміни розміру вікна
;   "refresh"  — (необов'язково) функція, що перечитує значення з Settings
;
;   "onShow"   — (необов'язково) функція, що викликається після показу вкладки
;
; ЯК ДОДАТИ ВКЛАДКУ: допиши її в MAIN_PAGES і зроби функцію BuildXxxPage(g),
; яка додає контроли нижче y=110 і повертає такий Map.

MAIN_TITLE := "LSPD Binder"
mainWin := 0             ; Map зі станом вікна, або 0 якщо вікно закрите
editorGuiCtx := 0        ; контекст вкладки "Бінди"
editorBtnSuspend := 0    ; кнопка "Призупинити біндер"

MAIN_PAGES := [
    { id: "binds",   label: "⚡ Бінди",    build: BuildBindsPage },
    { id: "profile", label: "👤 Профіль",  build: BuildProfilePage },
    { id: "hr",      label: "📝 Кадрові звіти", build: BuildHrReportsPage },
    { id: "recruit", label: "📢 Набір",    build: BuildRecruitPage },
    { id: "general", label: "⚙️ Загальне", build: BuildGeneralPage }
]

OpenMainWindow(page := "") {
    global mainWin, editorBtnSuspend
    if IsObject(mainWin) {
        try {
            mainWin["gui"].Show()
            if (page != "")
                ShowMainPage(page)
            return
        }
    }

    g := Gui("+Resize +MinSize720x440", MAIN_TITLE)
    SetDarkMode(g.Hwnd)
    g.BackColor := "191919"
    g.SetFont("s10 cAFAFAF q5", "Segoe UI")

    st := Map("gui", g, "page", "", "pages", Map(), "nav", Map(), "checks", Map())
    mainWin := st

    ; --- шапка ---
    iconPath := FileExist(A_ScriptDir "\icon.ico") ? A_ScriptDir "\icon.ico" : A_ScriptFullPath
    try g.Add("Picture", "x16 y12 w44 h44", iconPath)
    g.SetFont("s13 Bold cAFAFAF", "Segoe UI")
    g.Add("Text", "x70 y10 w400", "LSPD Binder")
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")
    st["subtitle"] := g.Add("Text", "x70 y36 w620", "")
    st["btnHelp"] := AddBtn(g, "x714 y20 w120 h32", "❓ Довідка", (*) => OpenHelpWindow())

    ; --- вкладки ---
    x := 16
    for p in MAIN_PAGES {
        bw := (StrLen(p.label) > 12) ? 150 : 120
        st["nav"][p.id] := AddBtn(g, "x" x " y68 w" bw " h30", p.label, MakeNavHandler(p.id))
        x += bw + 6
    }

    ; --- вміст вкладок ---
    for p in MAIN_PAGES
        st["pages"][p.id] := p.build.Call(g)

    ; --- пауза біндера (видно на всіх вкладках) ---
    editorBtnSuspend := AddBtn(g, "x636 y450 w196 h32", A_IsSuspended ? "▶️ Відновити біндер" : "⏹️ Призупинити біндер", (*) => ToggleSuspend())

    g.OnEvent("Close", MainWindowClose)
    g.OnEvent("Size", MainWindowResize)

    ShowMainPage(page != "" ? page : "binds")
    g.Show("w850 h540")
}

MakeNavHandler(id) {
    return (*) => ShowMainPage(id)
}

ShowMainPage(id) {
    global mainWin
    st := mainWin
    if !IsObject(st) || !st["pages"].Has(id)
        return
    for pid, pg in st["pages"]
        for c in pg["ctrls"]
            c.Visible := (pid = id)
    for pid, b in st["nav"]
        SetHoverBtnBg(b, (pid = id) ? "1A3A6A" : "333333")
    st["page"] := id
    st["subtitle"].Value := st["pages"][id]["subtitle"]
    if st["pages"][id].Has("onShow")      ; вкладка може показати/сховати свої контроли
        st["pages"][id]["onShow"]()
    DllCall("InvalidateRect", "Ptr", st["gui"].Hwnd, "Ptr", 0, "Int", 1)
}

MainWindowResize(thisGui, minMax, w, h) {
    global mainWin, editorBtnSuspend
    if (minMax = -1) || !IsObject(mainWin)
        return
    mainWin["btnHelp"].Move(w - 136, 20)
    if IsObject(editorBtnSuspend)
        editorBtnSuspend.Move(w - 212, h - 50)
    for pid, pg in mainWin["pages"]
        if pg.Has("resize")
            pg["resize"](w, h)
}

MainWindowClose(thisGui) {
    global mainWin, editorGuiCtx, editorBtnSuspend
    ForgetHoverBtns(thisGui.Hwnd)
    mainWin := 0
    editorGuiCtx := 0
    editorBtnSuspend := 0
    thisGui.Destroy()
}

; Після "Перечитати файли" — оновити поля вкладок значеннями з Settings.
RefreshMainWindowValues() {
    global mainWin
    if !IsObject(mainWin)
        return
    for pid, pg in mainWin["pages"]
        if pg.Has("refresh")
            pg["refresh"]()
}

; Синхронізує галочку у вкладці "Загальне", коли опцію змінили з трею.
SyncMainWindowCheck(name, value) {
    global mainWin
    if IsObject(mainWin) && mainWin["checks"].Has(name)
        try mainWin["checks"][name].Value := value
}

; =====================================================================
;                          ВКЛАДКА "ПРОФІЛЬ"
; =====================================================================
PROFILE_FIELDS := [
    { id: "Profile.name",       label: "Ім'я та прізвище персонажа", var: "{name}",    w: 260 },
    { id: "Profile.badge",      label: "Номер жетона",               var: "{badge}",   w: 120 },
    { id: "Profile.dept",       label: "Відділ (HRD, PD, SWAT...)",  var: "{dept}",    w: 120 },
    { id: "Profile.rank",       label: "Посада / звання",            var: "{rank}",    w: 260 },
    { id: "Profile.discord_id", label: "Discord ID (лише цифри)",    var: "{discord}", w: 260 }
]
PROFILE_PREVIEW := "/do На грудях висить посвідчення: [LSPD | {dept} | {name} | {badge}]."

BuildProfilePage(g) {
    ctrls := []
    edits := Map()
    y := 114
    for f in PROFILE_FIELDS {
        ctrls.Push(g.Add("Text", "x16 y" y " w300", f.label))
        e := g.Add("Edit", "x16 y" (y + 20) " w" f.w " Background333333 cAFAFAF", Cfg(f.id))
        ctrls.Push(e)
        ctrls.Push(g.Add("Text", "x" (16 + f.w + 10) " y" (y + 23) " w140 c777777", "у біндах: " f.var))
        edits[f.id] := e
        y += 52
    }

    status := g.Add("Text", "x146 y" (y + 14) " w300 c6FBF73", "")
    btnSave := AddBtn(g, "x16 y" (y + 8) " w120 h30", "💾 Зберегти", (*) => SaveProfile(edits, status))
    ctrls.Push(btnSave, status)

    ; --- права колонка: як працюють змінні ---
    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x470 y114 w364", "Як це працює"))
    g.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x470 y136 w364",
        "Пиши в TEXT-кроках біндів змінні замість своїх даних —`n"
        . "біндер підставить їх у момент натискання.`n"
        . "Змінив звання чи жетон тут — змінилось у всіх біндах,`n"
        . "а binds.txt можна віддати напарнику без правок.`n`n"
        . "{name} {badge} {dept} {rank} {discord} — з полів зліва`n"
        . "{date} — сьогоднішня дата, {time} — поточний час"))
    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x470 y278 w364", "Приклад"))
    g.SetFont("s9 Norm c777777", "Consolas")
    ctrls.Push(g.Add("Text", "x470 y300 w364", StrReplace(PROFILE_PREVIEW, ": [", ":`n[")))
    g.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    preview := g.Add("Text", "x470 y340 w364 h60", "")
    ctrls.Push(preview)
    g.SetFont("s10 cAFAFAF", "Segoe UI")

    UpdatePreview(*) {
        t := PROFILE_PREVIEW
        for f in PROFILE_FIELDS
            t := StrReplace(t, f.var, Trim(edits[f.id].Value))
        preview.Value := "→ " t
    }
    for id, e in edits
        e.OnEvent("Change", UpdatePreview)
    UpdatePreview()

    Refresh() {
        for f in PROFILE_FIELDS
            edits[f.id].Value := Cfg(f.id)
        UpdatePreview()
    }

    return Map("ctrls", ctrls, "refresh", Refresh
             , "subtitle", "Дані персонажа. Підставляються в бінди замість {name}, {badge} та інших змінних.")
}

SaveProfile(edits, status) {
    for id, e in edits
        SetCfg(id, Trim(e.Value))
    status.Value := "✔ Збережено"
    SetTimer(() => (status.Value := ""), -2500)
}

; =====================================================================
;                          ВКЛАДКА "ЗАГАЛЬНЕ"
; =====================================================================
BuildGeneralPage(g) {
    global mainWin
    ctrls := []

    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x16 y114 w600", "Функції"))
    g.SetFont("s10 Norm cAFAFAF", "Segoe UI")

    rowBody := AddCheckRow(g, 16, 140, 600, "Нагадування «ВДЯГНИ БОДІ-КАМЕРУ» на початку робочої зміни"
        , CfgBool("General.bodycam_reminder"), (v) => SetShiftWatch(v))
    g.SetFont("s9 c777777", "Segoe UI")
    ctrls.Push(rowBody["cb"], rowBody["lbl"], g.Add("Text", "x38 y162 w790", "Працює для 1920x1080 та інтерфейсу Quant RP; перевіряє екран раз на секунду і лише коли GTA у фокусі."))
    g.SetFont("s10 cAFAFAF", "Segoe UI")
    mainWin["checks"]["bodycam"] := rowBody["cb"]

    rowQuotes := AddCheckRow(g, 16, 192, 600, "«Ялинки»: права Alt + Б → «,  права Alt + Ю → »"
        , CfgBool("General.quotes"), (v) => SetQuotes(v))
    g.SetFont("s9 c777777", "Segoe UI")
    ctrls.Push(rowQuotes["cb"], rowQuotes["lbl"], g.Add("Text", "x38 y214 w790", "Працює в усіх програмах (Discord, браузер, гра...) на будь-якій розкладці."))
    g.SetFont("s10 cAFAFAF", "Segoe UI")
    mainWin["checks"]["quotes"] := rowQuotes["cb"]

    ; підпис без фіксованої ширини, щоб поле порогу стало одразу після тексту
    cbArmor := g.Add("Checkbox", "x16 y246 w16 h16" (CfgBool("General.armor_watch") ? " Checked" : ""))
    lblArmor := g.Add("Text", "x38 y244", "Підсвічувати рядок бронежилета, коли він нижче")
    cbArmor.OnEvent("Click", (c, *) => SetArmorWatch(c.Value))
    lblArmor.OnEvent("Click", (*) => (cbArmor.Value := !cbArmor.Value, SetArmorWatch(cbArmor.Value)))
    eArmorMin := g.Add("Edit", "x+6 y240 w46 h24 Number Limit3 Center Background333333 cAFAFAF", ArmorThreshold())
    eArmorMin.OnEvent("Change", OnArmorMin)
    g.SetFont("s9 c777777", "Segoe UI")
    lblArmorHint := g.Add("Text", "x+8 y245 w140", "(1–100)")
    g.SetFont("s10 cAFAFAF", "Segoe UI")
    lblArmorKey := g.Add("Text", "x548 y244 w130 Right", "Вкл/викл у грі:")
    pickArmor := AddKeyPicker(g, "x686 y240 w148 h26", Trim(Cfg("General.armor_hotkey"))
        , (k) => (SetCfg("General.armor_hotkey", k), ApplyArmorHotkey()))
    g.SetFont("s9 c777777", "Segoe UI")
    rowArmor := Map("cb", cbArmor, "lbl", lblArmor)
    ctrls.Push(cbArmor, lblArmor, eArmorMin, lblArmorHint, lblArmorKey, pickArmor["btn"], g.Add("Text", "x38 y268 w790", "Лише на зміні. Рамка навколо правого рядка над мінімапою, без звуку; КД на вдягання — горить рівно, після КД — сильно мигає."))
    g.SetFont("s10 cAFAFAF", "Segoe UI")
    mainWin["checks"]["armor"] := rowArmor["cb"]

    lblTimerKey := g.Add("Text", "x16 y294 w660", "⏱ Таймери з біндів (TIMER): клавіша — далі / прибрати, Shift + вона — стоп або меню")
    pickTimer := AddKeyPicker(g, "x686 y290 w148 h26", Trim(Cfg("General.timer_hotkey"))
        , (k) => (SetCfg("General.timer_hotkey", k), ApplyTimerHotkey()))
    ctrls.Push(lblTimerKey, pickTimer["btn"])

    rowGta := AddCheckRow(g, 16, 326, 390, "🎮 Бінди й клавіша таймерів — лише коли GTA у фокусі"
        , CfgBool("General.binds_gta_only"), (v) => SetCfg("General.binds_gta_only", v))
    ctrls.Push(rowGta["cb"], rowGta["lbl"])

    rowOpen := AddCheckRow(g, 16, 352, 390, "Відкривати це вікно одразу після запуску біндера"
        , CfgBool("General.open_on_start"), (v) => SetCfg("General.open_on_start", v))
    ctrls.Push(rowOpen["cb"], rowOpen["lbl"])
    mainWin["checks"]["open_on_start"] := rowOpen["cb"]

    rowBg := AddCheckRow(g, 420, 326, 414, "🔔 Тихий звук в Alt+Tab: таймер на нулі / етап набору"
        , CfgBool("General.bg_sound"), (v) => SetCfg("General.bg_sound", v))
    ctrls.Push(rowBg["cb"], rowBg["lbl"])

    ctrls.Push(g.Add("Text", "x16 y378 w818 h1 0x10"))

    g.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x16 y388 w600", "Файли налаштувань"))
    g.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    ctrls.Push(g.Add("Text", "x16 y408 w818",
        "Усе зберігається в папці config поруч із біндером: binds.txt — бінди, settings.ini — профіль, опції`n"
        . "і стан (активні набори, таймери), reports.txt — шаблони звітів. Після ручної правки — «Перечитати файли»."))
    g.SetFont("s10 cAFAFAF", "Segoe UI")

    ctrls.Push(AddBtn(g, "x16 y448 w190 h32",  "📂 Відкрити папку config", (*) => Run('explorer.exe "' ConfigDir '"')))
    ctrls.Push(AddBtn(g, "x216 y448 w190 h32", "📝 Відкрити settings.ini", (*) => Run('notepad.exe "' SettingsFile '"')))
    ctrls.Push(AddBtn(g, "x416 y448 w190 h32", "📝 Відкрити binds.txt",    (*) => Run('notepad.exe "' BindsFile '"')))
    ctrls.Push(AddBtn(g, "x616 y448 w190 h32", "🔄 Перечитати файли",       ReloadBinds))

    Refresh() {
        rowBody["cb"].Value := CfgBool("General.bodycam_reminder")
        rowOpen["cb"].Value := CfgBool("General.open_on_start")
        rowGta["cb"].Value := CfgBool("General.binds_gta_only")
        rowBg["cb"].Value := CfgBool("General.bg_sound")
        rowQuotes["cb"].Value := CfgBool("General.quotes")
        rowArmor["cb"].Value := CfgBool("General.armor_watch")
        if (eArmorMin.Value != ArmorThreshold())
            eArmorMin.Value := ArmorThreshold()
        lblArmorHint.Value := "(1–100)"
        pickArmor["set"](Trim(Cfg("General.armor_hotkey")))
        pickTimer["set"](Trim(Cfg("General.timer_hotkey")))
    }

    ; Поріг зберігається одразу; порожнє чи 0/понад 100 — не зберігаємо, лише підказка.
    OnArmorMin(*) {
        v := SafeInt(eArmorMin.Value, 0)
        if (v >= 1 && v <= 100) {
            SetCfg("General.armor_min", v)
            lblArmorHint.SetFont("c777777"), lblArmorHint.Value := "(1–100)  ✔ збережено"
            SetTimer(() => (lblArmorHint.Value := "(1–100)"), -2000)
        } else {
            lblArmorHint.SetFont("cFF6A5A"), lblArmorHint.Value := "введи число від 1 до 100"
        }
    }

    return Map("ctrls", ctrls, "refresh", Refresh, "subtitle", "Загальні опції біндера та файли налаштувань.")
}
