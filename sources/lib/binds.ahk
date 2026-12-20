; =====================================================================
;   binds.ahk — бінди: читання/запис config\binds.txt, реєстрація
;   гарячих клавіш, виконання бінд-дій, меню вибору (кілька біндів на
;   одній клавіші).
; =====================================================================

binds          := []      ; поточні бінди (масив об'єктів)
lastUsed       := Map()   ; клавіша → час останнього спрацювання (для КД)
hotkeyHandlers := Map()   ; клавіша → handler, щоб правильно вмикати/вимикати
bindBusy       := false   ; зараз виконується бінд-дія
stopBind       := false   ; Esc попросив зупинити бінд-дію
setMenuState   := Map("gui", 0, "enabled", [], "grp", 0)

; ---------------------------------------------------------------------
;                 ШАБЛОН binds.txt ЗА ЗАМОВЧУВАННЯМ
; ---------------------------------------------------------------------
DefaultBindsTemplate() {
    return "
    (
; ====================== КОНФІГ БІНДІВ =======================
; Формат бінда-дії:
;   [клавіша] Назва          ; Назва ... OFF = бінд вимкнено
;   (кд_мс)                  ; перезарядка, за замовчуванням 1000 мс
;   KEY клавіша              ; натиснути клавішу (і комбінації: KEY Ctrl+V)
;   TEXT "текст"             ; вставити текст
;   WAIT мс                  ; пауза
; Формат бінда-картинки:
;   [клавіша] Назва
;   IMG "пряме посилання на картинку"
;   (x, y, прозорість 0-255, масштаб %)
; У TEXT можна писати {name} {badge} {dept} {rank} {discord} {date} {time} —
; їх значення задаються у вкладці "Профіль" (або в settings.ini).
; Повна довідка: вікно біндера → "❓ Довідка".
; ============================================================

[F5] Представитись
(200)
KEY Enter
TEXT "/do На грудях висить бейдж: [LSPD | {dept} | {name} | {badge}]."
KEY Enter

[Ctrl+F6] Приклад: комбінація як клавіша активації
(1000)
KEY Enter
TEXT "/me готовий до виконання наказу."
KEY Enter

[F6] Арешт OFF
(3000)
KEY F6
TEXT "/me Дістану КПК, заповню бланк арешту, передам слідчому."
KEY Enter
WAIT 500
KEY F6
TEXT "/do Бланк арешту заповнений, на столі у слідчого."
KEY Enter

[F7] Статті OFF
IMG "https://dasv.me/lspdq/codes.png"
(0,0)

[F8] Процесуальний кодекс
IMG "https://dasv.me/lspdq/procedural.png"
(50,50,180)
    )"
}

; Створює binds.txt зі шаблону, якщо файлу ще немає.
EnsureBindsFile() {
    if FileExist(BindsFile)
        return
    try {
        FileAppend(DefaultBindsTemplate(), BindsFile, "UTF-8")
    } catch as e {
        MsgBox("Не вдалося створити binds.txt: " e.Message, "LSPD Binder", "Icon!")
        ExitApp()
    }
    MsgBox("Файл з біндами не знайдено — створено новий config\binds.txt з прикладами.`n`n"
         . "Бінди редагуються у вікні біндера (ЛКМ по іконці в треї).`n"
         . "Якщо користуєшся біндером вперше — загляни в довідку.", "LSPD Binder", "Icon!")
}

; ---------------------------------------------------------------------
;                          ПАРСЕР binds.txt
; ---------------------------------------------------------------------
ParseBinds(path) {
    text := FileRead(path, "UTF-8")
    rawLines := StrSplit(text, "`n", "`r")

    ; прибираємо коментарі й пусті рядки, зберігаючи порядок
    lines := []
    for line in rawLines {
        t := Trim(line)
        if (t = "" || SubStr(t, 1, 1) = ";")
            continue
        lines.Push(t)
    }

    result := []
    i := 1
    n := lines.Length

    while (i <= n) {
        line := lines[i]
        if !RegExMatch(line, "^\[(.+?)\](.*)$", &m) {
            i++
            continue
        }
        key := m[1]
        name := Trim(m[2])
        enabled := true
        if RegExMatch(name, "i)\s+OFF$") {
            enabled := false
            name := Trim(SubStr(name, 1, StrLen(name) - 4))
        } else if (name = "OFF" || name = "off") {
            enabled := false
            name := ""
        }
        i++
        if (i > n)
            break

        ; --- бінд-картинка ---
        if RegExMatch(lines[i], '^IMG\s+"(.+)"$', &mImg) {
            url := mImg[1]
            i++
            x := 0, y := 0, opacity := 255, scale := 100
            if (i <= n) && RegExMatch(lines[i], "^\(\s*(-?\d*)\s*,\s*(-?\d*)\s*(?:,\s*(\d*)\s*(?:,\s*(\d+)\s*)?)?\)$", &mPos) {
                if (Trim(mPos[1]) != "")
                    x := Integer(mPos[1])
                if (Trim(mPos[2]) != "")
                    y := Integer(mPos[2])
                if (mPos.Count >= 3 && Trim(mPos[3]) != "")
                    opacity := Integer(mPos[3])
                if (mPos.Count >= 4 && Trim(mPos[4]) != "")
                    scale := Integer(mPos[4])
                i++
            }
            result.Push({ type: "image", key: key, name: name, enabled: enabled, url: url, x: x, y: y, opacity: opacity, scale: scale })
            continue
        }

        ; --- бінд-дія (послідовність кроків) ---
        cooldown := 1000
        if (i <= n) && RegExMatch(lines[i], "^\(\s*(\d+)\s*\)$", &mCd) {
            cooldown := Integer(mCd[1])
            i++
        }

        steps := []
        while (i <= n) && !RegExMatch(lines[i], "^\[.+?\]") {
            if (step := ParseStepLine(lines[i]))
                steps.Push(step)
            i++
        }
        result.Push({ type: "action", key: key, name: name, enabled: enabled, cooldown: cooldown, steps: steps })
    }
    return result
}

; Один рядок кроку бінда → {action, value[, name]} або 0, якщо не розібрали.
ParseStepLine(stepLine) {
    stepLine := Trim(stepLine)
    if RegExMatch(stepLine, "i)^KEY\s+(.+)$", &mKey)
        return { action: "key", value: Trim(mKey[1]) }
    if RegExMatch(stepLine, 'i)^TEXT\s+"(.*)"$', &mTxt)
        return { action: "text", value: mTxt[1] }
    if RegExMatch(stepLine, "i)^WAIT\s+(\d+)$", &mWait)
        return { action: "wait", value: Integer(mWait[1]) }
    if RegExMatch(stepLine, 'i)^(?:TIMER|PAUSE)(?:\s+(\d+(?::\d{1,2}){0,2}))?\s*(?:"(.*)")?$', &mTmr)
        return { action: "timer", value: mTmr[1], name: mTmr[2] }
    return 0
}

; Крок → рядок binds.txt (порожньо — невідомий крок).
StepToLine(s) {
    if (s.action = "key")
        return "KEY " s.value
    if (s.action = "text")
        return "TEXT `"" s.value "`""
    if (s.action = "wait")
        return "WAIT " s.value
    if (s.action = "timer")
        return "TIMER" (s.value != "" ? " " s.value : "") (s.name != "" ? " `"" s.name "`"" : "")
    return ""
}

; Перетворює список біндів назад у текст binds.txt.
SerializeBinds(list) {
    out := ""
    for b in list {
        namePart := (b.HasProp("name") && Trim(b.name) != "") ? " " Trim(b.name) : ""
        offPart := b.enabled ? "" : " OFF"
        out .= "[" b.key "]" namePart offPart "`n"
        if (b.type = "action") {
            if (b.cooldown != 1000)
                out .= "(" b.cooldown ")`n"
            for s in b.steps
                if ((line := StepToLine(s)) != "")
                    out .= line "`n"
        } else {
            out .= "IMG `"" b.url "`"`n"
            opStr := "(" b.x "," b.y
            if (b.HasProp("scale") && b.scale != 100)
                opStr .= "," b.opacity "," b.scale
            else if (b.opacity != 255)
                opStr .= "," b.opacity
            opStr .= ")"
            out .= opStr "`n"
        }
        out .= "`n"
    }
    return out
}

; Зберігає бінди у файл і одразу застосовує. true = успіх.
SaveBinds(list) {
    try {
        tmp := BindsFile ".tmp"
        try FileDelete(tmp)
        FileAppend(SerializeBinds(list), tmp, "UTF-8")
        FileMove(tmp, BindsFile, 1)      ; заміна "одним рухом" — файл не лишиться напівзаписаним
        ApplyBinds(list)
        return true
    } catch as e {
        MsgBox("Помилка збереження біндів: " e.Message, "Помилка", "Icon!")
        return false
    }
}

; ---------------------------------------------------------------------
;         КЛАВІШІ: "Ctrl+F1" → "^F1", "KEY Ctrl+V" → "^v" і т.д.
; ---------------------------------------------------------------------
; Перетворює клавішу активації типу "Ctrl+F1" чи "~Ctrl+Shift+Esc"
; на нативний синтаксис AHK-хоткея "^F1" / "~^+Esc". Якщо клавіша вже
; написана нативно (напр. "^F1" чи просто "F1", "[", "]") - лишає як є.
ResolveTriggerKey(rawKey) {
    prefix := ""
    key := rawKey
    if (SubStr(key, 1, 1) = "~") {
        prefix := "~"
        key := SubStr(key, 2)
    }

    if InStr(key, "+") && RegExMatch(key, "i)^(ctrl|control|alt|shift|win|windows|lwin|rwin)\+") {
        parts := StrSplit(key, "+")
        keyPart := Trim(parts[parts.Length])
        modPart := ""
        Loop parts.Length - 1
            modPart .= KeyComboModSymbol(parts[A_Index])
        return prefix modPart keyPart
    }
    return prefix key
}

; Модифікатори: Ctrl/Control, Alt, Shift, Win/Windows. Регістр не важливий.
KeyComboModSymbol(name) {
    switch StrLower(Trim(name)) {
        case "ctrl", "control": return "^"
        case "alt": return "!"
        case "shift": return "+"
        case "win", "windows", "lwin", "rwin": return "#"
    }
    return "" ; невідомий модифікатор - просто ігнорується
}

; Перетворює назву однієї клавіші у безпечний для Send() токен.
; Одиночні "звичайні" символи шлються напряму (v, [, ], ;),
; а іменовані клавіші (Enter, F1...) та спецсимволи Send (^ + ! # { })
; обов'язково загортаються у фігурні дужки, щоб не зламати синтаксис.
SendableKeyToken(key) {
    if (key = "{")
        return "{{}"
    if (key = "}")
        return "{}}"
    ; одна літера — завжди маленька: "^V" для Send означало б Ctrl+Shift+V
    if (StrLen(key) = 1 && !InStr("^+!#", key))
        return RegExMatch(key, "^\p{Lu}$") ? StrLower(key) : key
    return "{" key "}"
}

; Перетворює весь текст кроку ("V" або "Ctrl+Shift+V") в готовий рядок для Send().
ParseKeyCombo(value) {
    parts := StrSplit(value, "+")
    if (parts.Length <= 1)
        return SendableKeyToken(Trim(value))

    keyPart := Trim(parts[parts.Length])
    modPart := ""
    Loop parts.Length - 1
        modPart .= KeyComboModSymbol(parts[A_Index])
    return modPart SendableKeyToken(keyPart)
}

; ---------------------------------------------------------------------
;                   РЕЄСТРАЦІЯ ГАРЯЧИХ КЛАВІШ
; ---------------------------------------------------------------------
; Бінди не спрацьовують, поки активне будь-яке вікно біндера
; (редактор, профіль, довідка...) — щоб вільно друкувати в полях.
BinderWindowActive() {
    return WinActive("ahk_pid " ProcessExist())
}

; Опція "лише в GTA": поза грою клавіші біндів не перехоплюються.
GtaOnlyBlocks() {
    return CfgBool("General.binds_gta_only") && !WinActive("ahk_exe GTA5.exe")
}

; Умова для всіх хоткеїв біндів. ВАЖЛИВО: це іменована функція, а не
; стрілка (*) => ... — AHK розрізняє умови HotIf за самим об'єктом
; функції, і лише з тим самим об'єктом можна вимкнути старий хоткей.
BindHotkeyCondition(*) {
    return !BinderWindowActive() && !GtaOnlyBlocks()
}

RegisterActionHandler(b) {
    return (*) => RunActionBind(b)
}
RegisterImageHandler(b) {
    return (*) => ToggleImageBind(b)
}
RegisterSetMenuHandler(grp) {
    return (*) => OpenSetMenu(grp)
}

ApplyBinds(newBinds) {
    global binds, imageGuis, hotkeyHandlers

    HotIf BindHotkeyCondition
    for resolvedKey, handler in hotkeyHandlers
        try Hotkey(resolvedKey, handler, "Off")
    HotIf
    hotkeyHandlers := Map()

    for k, g in imageGuis
        try g.Destroy()
    imageGuis.Clear()

    binds := newBinds
    ApplyKeyGroups(binds)
}

; Групує бінди за клавішею і реєструє хоткеї:
; якщо ключ один — запускає напряму, якщо кілька — відкриває меню вибору.
ApplyKeyGroups(bindList) {
    global hotkeyHandlers

    groups := Map()
    for b in bindList {
        rk := ResolveTriggerKey(b.key)
        if !groups.Has(rk)
            groups[rk] := []
        groups[rk].Push(b)
    }

    HotIf BindHotkeyCondition
    for rk, grp in groups {
        anyEnabled := false
        for b in grp {
            if b.enabled {
                anyEnabled := true
                break
            }
        }

        if (grp.Length = 1) {
            b := grp[1]
            handler := (b.type = "action") ? RegisterActionHandler(b) : RegisterImageHandler(b)
            enabledNow := b.enabled
        } else {
            handler := RegisterSetMenuHandler(grp)
            enabledNow := anyEnabled
        }
        hotkeyHandlers[rk] := handler
        try {
            Hotkey(rk, handler, enabledNow ? "On" : "Off")
        } catch as e {
            TrayTip("Клавіша [" rk "] не розпізнана: " e.Message, "LSPD Binder")
        }
    }
    HotIf
}

; Перечитує binds.txt і settings.ini (кнопка "Перечитати файли" / трей).
ReloadBinds(*) {
    global editorGuiCtx
    LoadSettings()
    SyncShiftWatchFromSettings()
    SyncArmorFromSettings()
    ApplyTimerHotkey()
    ApplyQuotes()
    ApplyHrReports()
    ApplyRecruitHotkeys()

    newBinds := ParseBinds(BindsFile)
    ApplyBinds(newBinds)
    PruneOrphanedCache(newBinds)
    RefreshHooks()

    if IsObject(editorGuiCtx) {
        try {
            editorGuiCtx["binds"] := newBinds
            EditorRefreshList(editorGuiCtx)
        }
    }
    RefreshMainWindowValues()
    TrayTip("binds.txt і settings.ini перечитано.", "Налаштування застосовано!")
}

; ---------------------------------------------------------------------
;                       ВИКОНАННЯ БІНД-ДІЙ
; ---------------------------------------------------------------------
SafeSleep(timeMs) {
    global stopBind
    end := A_TickCount + timeMs
    while (A_TickCount < end) {
        if stopBind
            return false
        Sleep(15)
    }
    return true
}

RunActionBind(b) {
    global lastUsed, bindBusy, stopBind
    now := A_TickCount
    key := b.key

    if lastUsed.Has(key) {
        elapsed := now - lastUsed[key]
        if (elapsed < b.cooldown) {
            remain := Round((b.cooldown - elapsed) / 1000, 1)
            ToolTip("КД: ще " remain " сек.")
            SetTimer(() => ToolTip(), -800)
            return
        }
    }

    ; захист від накладання: якщо вже виконується інший бінд-дія
    ; (наприклад, довгий з паузами WAIT), не даємо другому стартувати
    ; одночасно - інакше обидва одночасно чіпають буфер обміну.
    if bindBusy {
        ToolTip("Зачекай - виконується інший бінд...")
        SetTimer(() => ToolTip(), -800)
        return
    }

    lastUsed[key] := now
    RunStepList(b.steps, , , (b.HasProp("name") && Trim(b.name) != "") ? Trim(b.name) : b.key)
}

; Виконує список кроків (KEY / TEXT / WAIT ...). Спільне для біндів і
; режиму "Набір". expand — функція підстановки змінних у TEXT/CLIPBOARD;
; extra — (необов'язково) обробник додаткових кроків (напр. SCREENSHOT),
; повертає false, щоб перервати виконання.
; Крок CLIPBOARD "текст" лишає цей текст у буфері після завершення
; (замість повернення старого вмісту буфера).
; Крок TIMER, після якого є ще кроки, віддає їх у плашку таймера
; (timers.ahk) і завершує виконання — бінд продовжиться клавішею таймерів.
; title — назва бінда.
; Повертає true, якщо всі кроки виконано (не перервано Esc).
RunStepList(steps, expand := ExpandVars, extra := 0, title := "") {
    global bindBusy, stopBind
    if bindBusy {
        ToolTip("Зачекай - виконується інший бінд...")
        SetTimer(() => ToolTip(), -800)
        return false
    }
    bindBusy := true
    stopBind := false
    oldClip := ClipboardAll()
    needRestore := false
    keepClip := ""
    completed := false

    try {
        for i, step in steps {
            if stopBind
                break
            if (step.action = "key") {
                Send(ParseKeyCombo(step.value))
                if !SafeSleep(30)
                    break
            } else if (step.action = "text") {
                A_Clipboard := expand(step.value)
                if ClipWait(1) {
                    Send("^v")
                    needRestore := true
                    if !SafeSleep(150)
                        break
                }
            } else if (step.action = "wait") {
                if !SafeSleep(step.value)
                    break
            } else if (step.action = "clipboard") {
                keepClip := expand(step.value)
            } else if (step.action = "timer") {
                rest := []
                Loop steps.Length - i
                    rest.Push(steps[i + A_Index])
                StartTimer(ParseTimerDuration(step.value), expand(step.name), rest, expand, extra, title)
                if rest.Length
                    break                              ; решта — після "далі"
            } else if extra {
                if !extra(step)
                    break
            }
        }
        completed := !stopBind
    } finally {
        if (keepClip != "")
            A_Clipboard := keepClip
        else if needRestore
            A_Clipboard := oldClip
        bindBusy := false
    }
    return completed
}

; ---------------------------------------------------------------------
;     Esc: зупиняє бінд-дію, закриває меню вибору та картинки
; ---------------------------------------------------------------------
AnyGuiOpenOrBindRunning() {
    global imageGuis, setMenuState, bindBusy
    return bindBusy || (imageGuis.Count > 0) || IsObject(setMenuState["gui"])
}

#HotIf AnyGuiOpenOrBindRunning()
Esc:: {
    global imageGuis, bindBusy, stopBind
    if bindBusy
        stopBind := true
    CloseSetMenu()
    for k, g in imageGuis
        try g.Destroy()
    imageGuis.Clear()
}
#HotIf

; ---------------------------------------------------------------------
;          МЕНЮ ВИБОРУ (кілька біндів на одній клавіші)
; ---------------------------------------------------------------------
IsSetMenuOpen() {
    global setMenuState
    return IsObject(setMenuState["gui"])
}

#HotIf IsSetMenuOpen()
1::
2::
3::
4::
5::
6::
7::
8::
9::
0::
Numpad1::
Numpad2::
Numpad3::
Numpad4::
Numpad5::
Numpad6::
Numpad7::
Numpad8::
Numpad9::
Numpad0::
{
    idx := Integer(StrReplace(A_ThisHotkey, "Numpad", ""))
    if (idx = 0)
        idx := 10
    RunSetMenuByIndex(idx)
}
#HotIf

; Закриває меню вибору: знімає WM_ACTIVATE, GUI
CloseSetMenu() {
    global setMenuState
    OnMessage(0x0006, SetMenuDeactivate, 0)
    setMenuState["enabled"] := []
    setMenuState["grp"] := 0
    if IsObject(setMenuState["gui"]) {
        try setMenuState["gui"].Destroy()
        setMenuState["gui"] := 0
    }
}

; WM_ACTIVATE handler — закриває меню при деактивації вікна
SetMenuDeactivate(wParam, lParam, msg, hwnd) {
    global setMenuState
    g := setMenuState["gui"]
    if IsObject(g) && (hwnd = g.Hwnd) && ((wParam & 0xFFFF) = 0)
        SetTimer(CloseSetMenu, -1)
}

OpenSetMenu(grp) {
    global setMenuState

    if (setMenuState["grp"] == grp && IsObject(setMenuState["gui"])) {
        CloseSetMenu()
        return
    }

    CloseSetMenu()
    setMenuState["grp"] := grp

    ; лише увімкнені бінди (максимум 10)
    enabled := []
    for b in grp {
        if b.enabled {
            enabled.Push(b)
            if (enabled.Length = 10)
                break
        }
    }
    if (enabled.Length = 0)
        return

    ; лише один увімкнений — виконуємо одразу без меню
    if (enabled.Length = 1) {
        RunBind(enabled[1])
        return
    }
    setMenuState["enabled"] := enabled

    items := []
    for idx, b in enabled
        items.Push("[" (idx = 10 ? 0 : idx) "] | " ((b.HasProp("name") && Trim(b.name) != "") ? b.name : b.key))
    menuGui := ShowChoiceMenu(items, 178)
    setMenuState["gui"] := menuGui

    menuGui.OnEvent("Escape", (*) => CloseSetMenu())
    OnMessage(0x0006, SetMenuDeactivate)
}

; Малює меню-список знизу по центру екрана (спільне для біндів і модулів).
; items — масив підписів; opacity — 0..255. Повертає Gui.
ShowChoiceMenu(items, opacity := 178, onClick := 0) {
    g := Gui("-Caption +AlwaysOnTop +ToolWindow +Border +E0x08000000" (onClick ? "" : " +E0x20"))
    g.BackColor := "191919"

    btnW := 400, btnH := 36, padX := 12, padY := 10, gap := 5

    g.SetFont("s9 c888888", "Segoe UI")
    g.Add("Text", "x" padX " y" padY " w" btnW " Center", "Оберіть дію (Esc — скасувати)")
    yPos := padY + 22

    for idx, label in items {
        btn := g.Add("Text", "x" padX " y" yPos " w" btnW " h" btnH " Background222222 +0x200 Border", "  " label)
        btn.SetFont("s10 cAFAFAF", "Segoe UI")
        if onClick
            btn.OnEvent("Click", MakeIndexHandler(onClick, idx))
        yPos += btnH + gap
    }

    ; між центром екрана та низом
    menuW := btnW + padX * 2
    menuH := yPos + padY
    posX  := (A_ScreenWidth - menuW) // 2
    posY  := (A_ScreenHeight // 2 + A_ScreenHeight) // 2 - menuH // 2

    g.Show("x" posX " y" posY " w" menuW " h" menuH " NA")
    WinSetTransparent(opacity, g)
    return g
}

MakeIndexHandler(fn, idx) {
    return (*) => fn(idx)
}

RunBind(b) {
    if (b.type = "action")
        RunActionBind(b)
    else
        ToggleImageBind(b)
}

RunSetMenuByIndex(idx) {
    global setMenuState
    enabled := setMenuState["enabled"]
    if (idx <= enabled.Length) {
        b := enabled[idx]
        CloseSetMenu()
        RunBind(b)
    }
}
