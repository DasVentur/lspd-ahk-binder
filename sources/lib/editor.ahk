; =====================================================================
;   editor.ahk — вкладка "Бінди" головного вікна: список біндів,
;   додавання/редагування/видалення, дублювання, перетягування,
;   Undo/Redo (Ctrl+Z / Ctrl+Y), копіювання (Ctrl+C / Ctrl+V).
; =====================================================================
; Контекст редактора (ctx) — Map:
;   "binds" — масив біндів, що редагується
;   "lv"    — ListView зі списком
;   "gui"   — головне вікно (власник діалогів)

UndoStack := []
RedoStack := []
SkipDeleteConfirm := false
CopiedBind := 0

; Будує вкладку "Бінди" у вікні g. Повертає опис сторінки для main_window.
BuildBindsPage(g) {
    global editorGuiCtx

    lv := g.Add("ListView", "x16 y110 w818 h325 -Multi +LV0x10 +Checked -Grid Background191919 cAFAFAF", ["Клавіша", "Назва", "Тип", "Опис"])
    ; Темна тема для ListView та його заголовку (SysHeader32 — окремий контрол)
    DllCall("uxtheme\SetWindowTheme", "ptr", lv.Hwnd, "str", "DarkMode_ItemsView", "ptr", 0)
    hHeader := SendMessage(0x101F, 0, 0, lv.Hwnd) ; LVM_GETHEADER
    DllCall("uxtheme\SetWindowTheme", "ptr", hHeader, "str", "DarkMode_ItemsView", "ptr", 0)
    SetHeaderTextColor(lv, hHeader, 0xC8C8C8)
    ; CHECKBOXES | FULLROWSELECT | DOUBLEBUFFER (без сітки)
    SendMessage(0x1036, 0xFFFFFFFF, 0x4 | 0x20 | 0x10000, lv.Hwnd)
    lv.ModifyCol(1, 65)
    lv.ModifyCol(2, 170)
    lv.ModifyCol(3, 70)
    lv.ModifyCol(4, 509)

    ctx := Map("binds", ParseBinds(BindsFile), "lv", lv, "gui", g)
    editorGuiCtx := ctx

    btnAdd  := AddBtn(g, "x16 y450 w120 h32",  "➕ Додати",     (*) => EditorOpenAdd(ctx))
    btnEdit := AddBtn(g, "x146 y450 w120 h32", "✏️ Редагувати", (*) => EditorBtnEdit(ctx))
    btnDel  := AddBtn(g, "x276 y450 w120 h32", "🗑️ Видалити",   (*) => EditorBtnDel(ctx))
    btnDup  := AddBtn(g, "x406 y450 w120 h32", "📋 Дублювати",  (*) => EditorBtnDup(ctx))

    EditorRefreshList(ctx)

    lv.OnEvent("DoubleClick", (ctrl, row) => (row > 0 ? EditorOpenEdit(ctx, row) : 0))
    lv.OnEvent("ItemCheck", EditorItemCheck.Bind(ctx))
    lv.OnNotify(-109, EditorDragDrop.Bind(ctx))   ; LVN_BEGINDRAG

    Resize(w, h) {
        lv.Move(,, w - 32, h - 176)
        btnAdd.Move(16,  h - 50)
        btnEdit.Move(146, h - 50)
        btnDel.Move(276,  h - 50)
        btnDup.Move(406,  h - 50)
    }

    return Map("ctrls", [lv, btnAdd, btnEdit, btnDel, btnDup]
             , "resize", Resize
             , "subtitle", "Вибери бінд зі списку або додай новий. Подвійний клік — редагувати.")
}

; ---------------------------------------------------------------------
;        СВІТЛІШИЙ ТЕКСТ ЗАГОЛОВКІВ КОЛОНОК (Клавіша / Назва / ...)
; ---------------------------------------------------------------------
; У темній темі Windows малює заголовки темно-сірим. Заголовок повідомляє
; про малювання своєму батьку (ListView), тому ListView "підписуємо"
; (SetWindowSubclass) і на кожен заголовок колонки ставимо свій колір тексту.
; rgb — колір у форматі 0xRRGGBB.
SetHeaderTextColor(lv, hHeader, rgb) {
    static proc := CallbackCreate(_LvHeaderSubclassProc, , 6)
    bgr := ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | ((rgb >> 16) & 0xFF)
    DllCall("comctl32\SetWindowSubclass", "Ptr", lv.Hwnd, "Ptr", proc, "UPtr", hHeader, "UPtr", bgr)
}

_LvHeaderSubclassProc(hWnd, uMsg, wParam, lParam, hHeader, bgr) {
    if (uMsg = 0x4E) {                                            ; WM_NOTIFY
        if (NumGet(lParam, 0, "Ptr") = hHeader)                   ; NMHDR.hwndFrom
        && (NumGet(lParam, 2 * A_PtrSize, "Int") = -12) {         ; NMHDR.code = NM_CUSTOMDRAW
            stage := NumGet(lParam, A_PtrSize = 8 ? 24 : 12, "UInt")
            if (stage = 0x1)                                      ; CDDS_PREPAINT
                return 0x20                                       ; CDRF_NOTIFYITEMDRAW
            if (stage = 0x10001) {                                ; CDDS_ITEMPREPAINT
                DllCall("SetTextColor", "Ptr", NumGet(lParam, A_PtrSize = 8 ? 32 : 16, "Ptr"), "UInt", bgr)
                return 0                                          ; CDRF_DODEFAULT
            }
        }
    }
    return DllCall("comctl32\DefSubclassProc", "Ptr", hWnd, "UInt", uMsg, "Ptr", wParam, "Ptr", lParam, "Ptr")
}

; Ctrl+Z / Ctrl+Y / Ctrl+C / Ctrl+V / Del — лише коли відкрита вкладка "Бінди"
IsBindsPageActive() {
    global mainWin, editorGuiCtx
    return IsObject(mainWin) && IsObject(editorGuiCtx) && (mainWin["page"] = "binds")
        && WinActive("ahk_id " mainWin["gui"].Hwnd)
}

#HotIf IsBindsPageActive()
^z:: EditorUndo(editorGuiCtx)
^y:: EditorRedo(editorGuiCtx)
^c:: EditorBtnCopy(editorGuiCtx)
^v:: EditorBtnPaste(editorGuiCtx)
Del:: EditorBtnDel(editorGuiCtx)
#HotIf

EditorRefreshList(ctx) {
    lv := ctx["lv"]
    lv.Delete()
    for b in ctx["binds"] {
        name := b.HasProp("name") ? b.name : ""
        if (b.type = "action") {
            desc := ""
            for s in b.steps {
                if (s.action = "text")
                    desc .= s.value " | "
                else if (s.action = "key")
                    desc .= "[" s.value "] "
                else if (s.action = "wait")
                    desc .= "WAIT(" s.value "ms) "
                else if (s.action = "timer")
                    desc .= "⏱ " Trim(s.value " " s.name) " | "
            }
            desc := RTrim(desc, " |")
            lv.Add(b.enabled ? "Check" : "", b.key, name, "Дія", desc)
        } else {
            lv.Add(b.enabled ? "Check" : "", b.key, name, "Картинка", b.url)
        }
    }
}

EditorSaveQuiet(ctx) {
    SaveBinds(ctx["binds"])
}

EditorItemCheck(ctx, ctrl, item, checked) {
    EditorPushHistory(ctx)
    ctx["binds"][item].enabled := checked
    EditorSaveQuiet(ctx)
}

EditorParseSteps(rawText, &outCooldown, &outSteps) {
    outCooldown := 1000
    outSteps := []
    for rawLine in StrSplit(rawText, "`n", "`r") {
        t := Trim(rawLine)
        if (t = "")
            continue
        if RegExMatch(t, "^\(\s*(\d+)\s*\)$", &m)
            outCooldown := Integer(m[1])
        else if RegExMatch(t, "i)^KEY\s+(.+)$", &m)
            outSteps.Push({ action: "key", value: Trim(m[1]) })
        else if RegExMatch(t, 'i)^TEXT\s+"(.*)"$', &m)
            outSteps.Push({ action: "text", value: m[1] })
        else if RegExMatch(t, "i)^WAIT\s+(\d+)$", &m)
            outSteps.Push({ action: "wait", value: Integer(m[1]) })
        else if RegExMatch(t, 'i)^(?:TIMER|PAUSE)(?:\s+(\d+(?::\d{1,2}){0,2}))?\s*(?:"(.*)")?$', &m)
            outSteps.Push({ action: "timer", value: m[1], name: m[2] })
    }
}

EditorStepsToText(b) {
    t := ""
    if (b.cooldown != 1000)
        t .= "(" b.cooldown ")`n"
    for s in b.steps {
        if (s.action = "key")
            t .= "KEY " s.value "`n"
        else if (s.action = "text")
            t .= "TEXT `"" s.value "`"`n"
        else if (s.action = "wait")
            t .= "WAIT " s.value "`n"
        else if (s.action = "timer")
            t .= "TIMER" (s.value != "" ? " " s.value : "") (s.name != "" ? " `"" s.name "`"" : "") "`n"
    }
    return t
}

EditorBtnEdit(ctx) {
    row := ctx["lv"].GetNext(0)
    if (row > 0)
        EditorOpenEdit(ctx, row)
}

; ---------------------------------------------------------------------
;                        UNDO / REDO (до 50 кроків)
; ---------------------------------------------------------------------
CloneBindList(list) {
    arr := []
    for b in list
        arr.Push(CloneBind(b))
    return arr
}

CloneBind(b) {
    nb := b.Clone()
    if (nb.type = "action" && nb.HasProp("steps")) {
        nb.steps := []
        for s in b.steps
            nb.steps.Push(s.Clone())
    }
    return nb
}

EditorPushHistory(ctx) {
    global UndoStack, RedoStack
    UndoStack.Push(CloneBindList(ctx["binds"]))
    if (UndoStack.Length > 50)
        UndoStack.RemoveAt(1)
    RedoStack := []
}

EditorUndo(ctx) {
    global UndoStack, RedoStack
    if (UndoStack.Length = 0)
        return
    RedoStack.Push(CloneBindList(ctx["binds"]))
    ctx["binds"] := UndoStack.Pop()
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
}

EditorRedo(ctx) {
    global UndoStack, RedoStack
    if (RedoStack.Length = 0)
        return
    UndoStack.Push(CloneBindList(ctx["binds"]))
    ctx["binds"] := RedoStack.Pop()
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
}

; ---------------------------------------------------------------------
;                 ВИДАЛЕННЯ / ДУБЛЮВАННЯ / КОПІЮВАННЯ
; ---------------------------------------------------------------------
EditorBtnDel(ctx) {
    global SkipDeleteConfirm
    row := ctx["lv"].GetNext(0)
    if (row = 0)
        return
    key := ctx["binds"][row].key

    if !SkipDeleteConfirm {
        msgGui := Gui("-Caption +AlwaysOnTop +ToolWindow +Border +Owner" ctx["gui"].Hwnd, "Підтвердження видалення")
        SetDarkMode(msgGui.Hwnd)
        msgGui.BackColor := "191919"
        msgGui.SetFont("s10 cAFAFAF", "Segoe UI")
        msgGui.Add("Text", "x15 y15 w250 Center", "Видалити бінд [" key "]?")
        remember := AddCheckRow(msgGui, 15, 45, 250, "Запам'ятати мій вибір", false, (*) => 0)
        res := ""
        btnYes := AddBtn(msgGui, "x20 y75 w100 h28", "Так", (*) => (res := "Yes", SkipDeleteConfirm := remember["cb"].Value, msgGui.Destroy()))
        btnNo  := AddBtn(msgGui, "x160 y75 w100 h28", "Ні", (*) => (res := "No", msgGui.Destroy()))
        msgGui.Show("w280 h115")
        WinWaitClose(msgGui.Hwnd)
        if (res != "Yes")
            return
    }

    EditorPushHistory(ctx)
    ctx["binds"].RemoveAt(row)
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
}

EditorBtnDup(ctx) {
    row := ctx["lv"].GetNext(0)
    if (row = 0)
        return
    EditorPushHistory(ctx)
    ctx["binds"].InsertAt(row + 1, CloneBind(ctx["binds"][row]))
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
    ctx["lv"].Modify(0, "-Select")
    ctx["lv"].Modify(row + 1, "Select Vis Focus")
}

EditorBtnCopy(ctx) {
    global CopiedBind
    row := ctx["lv"].GetNext(0)
    if (row > 0)
        CopiedBind := CloneBind(ctx["binds"][row])
}

EditorBtnPaste(ctx) {
    global CopiedBind
    if !IsObject(CopiedBind)
        return
    EditorPushHistory(ctx)
    newBind := CloneBind(CopiedBind)

    row := ctx["lv"].GetNext(0)
    if (row > 0) {
        ctx["binds"].InsertAt(row + 1, newBind)
        targetRow := row + 1
    } else {
        ctx["binds"].Push(newBind)
        targetRow := ctx["binds"].Length
    }
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
    ctx["lv"].Modify(0, "-Select")
    ctx["lv"].Modify(targetRow, "Select Vis Focus")
}

; ---------------------------------------------------------------------
;                  ПЕРЕТЯГУВАННЯ БІНДІВ МИШКОЮ
; ---------------------------------------------------------------------
EditorDragDrop(ctx, ctrl, lParam) {
    lv := ctx["lv"]
    dragRow := lv.GetNext(0, "Focused")
    if (dragRow = 0)
        return

    rowText := " ☰  " lv.GetText(dragRow, 1) " — " lv.GetText(dragRow, 2) "  "
    if (StrLen(rowText) > 40)
        rowText := SubStr(rowText, 1, 40) "..."

    ghost := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x20")
    ghost.BackColor := "191919"
    ghost.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    ghost.Add("Text", "x0 y4", rowText)
    WinSetTransparent(210, ghost)

    LVM_SETINSERTMARK := 0x10A6
    lvim := Buffer(16, 0)
    NumPut("UInt", 16, lvim, 0)

    POINT := Buffer(8)
    LVHITTESTINFO := Buffer(24, 0)

    While GetKeyState("LButton", "P") {
        Sleep(10)
        DllCall("GetCursorPos", "Ptr", POINT)
        mX := NumGet(POINT, 0, "Int")
        mY := NumGet(POINT, 4, "Int")

        try ghost.Show("x" (mX + 15) " y" (mY + 15) " NA AutoSize")

        DllCall("ScreenToClient", "Ptr", lv.Hwnd, "Ptr", POINT)
        cX := NumGet(POINT, 0, "Int")
        cY := NumGet(POINT, 4, "Int")

        NumPut("Int", cX, LVHITTESTINFO, 0)
        NumPut("Int", cY, LVHITTESTINFO, 4)

        target := SendMessage(0x1012, 0, LVHITTESTINFO.Ptr, lv.Hwnd)
        if (target >= 0) {
            NumPut("UInt", 0, lvim, 4)
            NumPut("Int", target, lvim, 8)
        } else if (cY > 0) {
            NumPut("UInt", 1, lvim, 4)
            NumPut("Int", ctx["binds"].Length - 1, lvim, 8)
        } else {
            NumPut("UInt", 0, lvim, 4)
            NumPut("Int", 0, lvim, 8)
        }
        SendMessage(LVM_SETINSERTMARK, 0, lvim.Ptr, lv.Hwnd)
    }

    NumPut("Int", -1, lvim, 8)
    SendMessage(LVM_SETINSERTMARK, 0, lvim.Ptr, lv.Hwnd)
    try ghost.Destroy()

    DllCall("GetCursorPos", "Ptr", POINT)
    DllCall("ScreenToClient", "Ptr", lv.Hwnd, "Ptr", POINT)
    cY := NumGet(POINT, 4, "Int")

    NumPut("Int", NumGet(POINT, 0, "Int"), LVHITTESTINFO, 0)
    NumPut("Int", cY, LVHITTESTINFO, 4)
    target := SendMessage(0x1012, 0, LVHITTESTINFO.Ptr, lv.Hwnd)

    if (target >= 0)
        finalTarget := target + 1
    else if (cY > 0)
        finalTarget := ctx["binds"].Length + 1
    else
        finalTarget := 1

    if (finalTarget > 0 && finalTarget != dragRow && finalTarget != dragRow + 1) {
        EditorPushHistory(ctx)
        if (finalTarget > ctx["binds"].Length)
            finalTarget := ctx["binds"].Length + 1
        temp := ctx["binds"][dragRow]
        ctx["binds"].RemoveAt(dragRow)
        if (dragRow < finalTarget)
            finalTarget--
        ctx["binds"].InsertAt(finalTarget, temp)
        EditorRefreshList(ctx)
        lv.Modify(finalTarget, "Select Focus")
        EditorSaveQuiet(ctx)
    }
}

; ---------------------------------------------------------------------
;                ДІАЛОГИ "ДОДАТИ" / "РЕДАГУВАТИ" БІНД
; ---------------------------------------------------------------------
; Підпис "Кроки:" + кнопка "i", що показує/ховає довідку по кроках і змінних.
; Повертає [підпис, кнопка] (щоб діалог "Додати" міг їх ховати).
AddStepsLabel(win, x, y) {
    lbl := win.Add("Text", "x" x " y" (y + 3) " w400", "Кроки бінду:")
    btn := AddBtn(win, "x" (x + 476) " y" y " w24 h22", "i", (*) => ToggleStepsHelp(win))
    return [lbl, btn]
}

; Вікно-довідка праворуч від діалогу. Значення змінних — живі (з профілю).
ToggleStepsHelp(owner) {
    static helps := Map()
    if helps.Has(owner.Hwnd) {
        alive := false
        try alive := WinExist("ahk_id " helps[owner.Hwnd].Hwnd)
        try helps[owner.Hwnd].Destroy()
        helps.Delete(owner.Hwnd)
        if alive
            return
    }
    h := Gui("+Owner" owner.Hwnd " +ToolWindow -MinimizeBox", "Кроки і змінні")
    SetDarkMode(h.Hwnd)
    h.BackColor := "191919"
    h.MarginX := 14, h.MarginY := 12
    h.OnEvent("Close", (*) => (helps.Delete(owner.Hwnd), 0))
    h.OnEvent("Escape", (g) => (helps.Delete(owner.Hwnd), g.Destroy()))
    q := Chr(34)
    h.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    h.Add("Text", "", "Кроки (кожен з нового рядка)")
    h.SetFont("s9 Norm cCFCFCF", "Consolas")
    h.Add("Text", "y+6",
          "(3000)               КД бінду в мс — першим рядком (замовч. 1000)`n"
        . "KEY Enter            натиснути клавішу: KEY T, KEY Ctrl+V, KEY Alt+F4`n"
        . "TEXT " q "текст" q "          вставити текст (зі змінними, див. нижче)`n"
        . "WAIT 500             пауза в мілісекундах`n"
        . "TIMER 5:00 " q "Назва" q "   таймер на екрані: 90 / 5:00 / 1:00:00`n"
        . "TIMER " q "Назва" q "        без часу — просто чекати")
    h.SetFont("s9 Norm c888888", "Segoe UI")
    tk := Trim(Cfg("General.timer_hotkey"))
    tk := (tk != "") ? tk : "(не задана — вкладка «Загальне»)"
    h.Add("Text", "y+6 w560", "Якщо після TIMER є ще кроки — вони чекають. Клавіша таймерів (зараз: " tk ") — далі,`n"
        . "будь-коли, не обов'язково чекати нуля. Shift + вона — стоп (решта кроків не виконується)`n"
        . "або меню, якщо таймерів кілька. Поки бінд чекає, інші бінди працюють.")
    h.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    h.Add("Text", "y+12", "Змінні в TEXT (і в назвах TIMER)")
    h.SetFont("s9 Norm cCFCFCF", "Consolas")
    vars := ["{name}", "{badge}", "{dept}", "{rank}", "{discord}", "{date}", "{time}", "{timesec}", "{datetime}", "{weekday}"]
    txt := ""
    for v in vars {
        val := ExpandVars(v)
        txt .= Format("{:-12}", v) (val != "" ? val : "— (заповни у «Профіль»)") "`n"
    }
    h.Add("Text", "y+6", RTrim(txt, "`n"))
    h.SetFont("s9 Norm c888888", "Segoe UI")
    h.Add("Text", "y+6 w560", "Профіль — вкладка «Профіль». Esc або «i» ще раз — закрити.")
    owner.GetPos(&ox, &oy, &ow)
    h.Show("Hide AutoSize")
    h.GetPos(, , &hw)
    hx := (ox + ow + 6 + hw <= A_ScreenWidth) ? ox + ow + 6 : Max(0, ox - hw - 6)
    h.Show("x" hx " y" oy " NA")
    helps[owner.Hwnd] := h
}

EditorEditActionOk(ctx, bindIdx, win, nameEdit, keyEdit, nativeCb, stepsBox, *) {
    newKey := (nativeCb.Value ? "~" : "") Trim(keyEdit.Value)
    if (newKey = "" || newKey = "~") {
        MsgBox("Клавіша не може бути порожньою!", "Помилка", "Icon!")
        return
    }
    EditorParseSteps(stepsBox.Value, &cd, &steps)
    if (steps.Length = 0) {
        MsgBox("Бінд має містити хоча б один крок!", "Помилка", "Icon!")
        return
    }
    EditorPushHistory(ctx)
    ctx["binds"][bindIdx] := { type: "action", name: Trim(nameEdit.Value), key: newKey, enabled: ctx["binds"][bindIdx].enabled, cooldown: cd, steps: steps }
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
    win.Destroy()
}

EditorEditImageOk(ctx, bindIdx, win, nameEdit, keyEdit, nativeCb, urlEdit, xEdit, yEdit, opEdit, scEdit, *) {
    newKey := (nativeCb.Value ? "~" : "") Trim(keyEdit.Value)
    if (newKey = "" || newKey = "~") {
        MsgBox("Клавіша не може бути порожньою!", "Помилка", "Icon!")
        return
    }
    newUrl := Trim(urlEdit.Value)
    if (newUrl = "") {
        MsgBox("URL не може бути порожнім!", "Помилка", "Icon!")
        return
    }
    EditorPushHistory(ctx)
    ctx["binds"][bindIdx] := { type: "image", name: Trim(nameEdit.Value), key: newKey, enabled: ctx["binds"][bindIdx].enabled
        , url: newUrl, x: SafeInt(xEdit.Value, 0), y: SafeInt(yEdit.Value, 0), opacity: SafeInt(opEdit.Value, 255), scale: SafeInt(scEdit.Value, 100) }
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
    win.Destroy()
}

; Спільна "шапка" діалогів: назва, клавіша, "Не перехоплювати".
_EditorDialogHeader(win, name, key) {
    win.Add("Text", "x12 y12", "Назва бінду:")
    nameEdit := win.Add("Edit", "x12 y30 w150 Background333333 cAFAFAF", name)

    win.Add("Text", "x172 y12", "Клавіша активац.:")
    isNative := (SubStr(key, 1, 1) = "~")
    keyEdit := win.Add("Edit", "x172 y30 w100 Background333333 cAFAFAF", isNative ? SubStr(key, 2) : key)
    native := AddCheckRow(win, 285, 31, 200, "Не перехоплювати", isNative, (*) => 0)
    return [nameEdit, keyEdit, native["cb"]]
}

_NewEditorDialog(ctx, title) {
    win := Gui("+Owner" ctx["gui"].Hwnd " +ToolWindow", title)
    SetDarkMode(win.Hwnd)
    win.BackColor := "191919"
    win.SetFont("s10 cAFAFAF", "Segoe UI")
    win.OnEvent("Close", (w) => ForgetHoverBtns(w.Hwnd))
    return win
}

EditorOpenEdit(ctx, bindIdx) {
    b := ctx["binds"][bindIdx]
    win := _NewEditorDialog(ctx, "Редагувати бінд [" b.key "]")
    hdr := _EditorDialogHeader(win, b.HasProp("name") ? b.name : "", b.key)
    nameEdit := hdr[1], keyEdit := hdr[2], nativeCb := hdr[3]

    if (b.type = "action") {
        AddStepsLabel(win, 12, 62)
        stepsBox := win.Add("Edit", "x12 y90 w500 h206 +Multi Background333333 cAFAFAF", EditorStepsToText(b))
        AddBtn(win, "x12 y308 w100 h28", "✔ Зберегти", EditorEditActionOk.Bind(ctx, bindIdx, win, nameEdit, keyEdit, nativeCb, stepsBox))
        AddBtn(win, "x122 y308 w100 h28", "❌ Скасувати", (*) => win.Destroy())
    } else {
        win.Add("Text", "x12 y60", "Посилання на зображення:")
        urlEdit := win.Add("Edit", "x12 y78 w500 Background333333 cAFAFAF", b.url)
        win.Add("Text", "x12 y108", "X відступ:")
        xEdit := win.Add("Edit", "x12 y126 w60 Background333333 cAFAFAF", b.x)
        win.Add("Text", "x92 y108", "Y відступ:")
        yEdit := win.Add("Edit", "x92 y126 w60 Background333333 cAFAFAF", b.y)
        win.Add("Text", "x172 y108", "Прозорість:")
        opEdit := win.Add("Edit", "x172 y126 w60 Background333333 cAFAFAF", b.opacity)
        win.Add("Text", "x252 y108", "Масштаб(%):")
        scEdit := win.Add("Edit", "x252 y126 w60 Background333333 cAFAFAF", b.HasProp("scale") ? b.scale : 100)
        AddBtn(win, "x12 y166 w100 h28", "✔ Зберегти", EditorEditImageOk.Bind(ctx, bindIdx, win, nameEdit, keyEdit, nativeCb, urlEdit, xEdit, yEdit, opEdit, scEdit))
        AddBtn(win, "x122 y166 w100 h28", "❌ Скасувати", (*) => win.Destroy())
    }
    win.Show("AutoSize")
}

EditorOpenAdd(ctx) {
    win := _NewEditorDialog(ctx, "Додати новий бінд")
    hdr := _EditorDialogHeader(win, "", "F10")
    nameEdit := hdr[1], keyEdit := hdr[2], nativeCb := hdr[3]

    win.Add("Text", "x12 y62", "Тип бінду:")
    typeDD := win.Add("DropDownList", "x12 y80 w150 Background333333 cAFAFAF", ["Дія (текст/клавіші)", "Картинка (IMG)"])
    typeDD.Value := 1

    lblSteps := AddStepsLabel(win, 12, 114)
    stepsBox := win.Add("Edit", "x12 y142 w500 h158 +Multi Background333333 cAFAFAF", "(1000)`nKEY T`nTEXT `"/me текст тут`"`nKEY Enter")

    lblUrl := win.Add("Text",  "x12 y114",  "Посилання на зображення:")
    urlEdit := win.Add("Edit", "x12 y132 w500 Background333333 cAFAFAF", "https://")
    lblX   := win.Add("Text",  "x12 y162",  "X відступ:")
    xEdit  := win.Add("Edit",  "x12 y180 w60 Background333333 cAFAFAF",  "0")
    lblY   := win.Add("Text",  "x92 y162",  "Y відступ:")
    yEdit  := win.Add("Edit",  "x92 y180 w60 Background333333 cAFAFAF", "0")
    lblOp  := win.Add("Text",  "x172 y162",  "Прозорість:")
    opEdit := win.Add("Edit",  "x172 y180 w60 Background333333 cAFAFAF", "255")
    lblSc  := win.Add("Text",  "x252 y162",  "Масштаб(%):")
    scEdit := win.Add("Edit",  "x252 y180 w60 Background333333 cAFAFAF", "100")

    imgCtrls := [lblUrl, urlEdit, lblX, xEdit, lblY, yEdit, lblOp, opEdit, lblSc, scEdit]
    for c in imgCtrls
        c.Visible := false

    typeDD.OnEvent("Change", (dd, *) => EditorAddTypeChange(dd.Value = 2, [lblSteps[1], lblSteps[2], stepsBox], imgCtrls))

    AddBtn(win, "x12 y312 w100 h28", "✔ Зберегти", EditorAddOk.Bind(ctx, win, nameEdit, keyEdit, nativeCb, typeDD, stepsBox, urlEdit, xEdit, yEdit, opEdit, scEdit))
    AddBtn(win, "x122 y312 w100 h28", "❌ Скасувати", (*) => win.Destroy())
    win.Show("AutoSize")
}

EditorAddTypeChange(isImg, actionCtrls, imgCtrls) {
    for c in actionCtrls
        c.Visible := !isImg
    for c in imgCtrls
        c.Visible := isImg
}

EditorAddOk(ctx, win, nameEdit, keyEdit, nativeCb, typeDD, stepsBox, urlEdit, xEdit, yEdit, opEdit, scEdit, *) {
    newKey := Trim(keyEdit.Value)
    if nativeCb.Value
        newKey := "~" newKey
    if (newKey = "" || newKey = "~") {
        MsgBox("Клавіша не може бути порожньою!", "Помилка", "Icon!")
        return
    }
    if (typeDD.Value = 1) {
        EditorParseSteps(stepsBox.Value, &cd, &steps)
        if (steps.Length = 0) {
            MsgBox("Бінд має містити хоча б один крок!", "Помилка", "Icon!")
            return
        }
        EditorPushHistory(ctx)
        ctx["binds"].Push({ type: "action", name: Trim(nameEdit.Value), key: newKey, enabled: true, cooldown: cd, steps: steps })
    } else {
        newUrl := Trim(urlEdit.Value)
        if (newUrl = "" || newUrl = "https://") {
            MsgBox("URL не може бути порожнім!", "Помилка", "Icon!")
            return
        }
        EditorPushHistory(ctx)
        ctx["binds"].Push({ type: "image", name: Trim(nameEdit.Value), key: newKey, enabled: true
            , url: newUrl, x: SafeInt(xEdit.Value, 0), y: SafeInt(yEdit.Value, 0), opacity: SafeInt(opEdit.Value, 255), scale: SafeInt(scEdit.Value, 100) })
    }
    EditorRefreshList(ctx)
    EditorSaveQuiet(ctx)
    win.Destroy()
}
