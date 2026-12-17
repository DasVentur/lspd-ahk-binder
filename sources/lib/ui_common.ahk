; =====================================================================
;   ui_common.ahk — спільні дрібниці для всіх вікон біндера:
;   темна тема, "кнопки" з підсвіткою при наведенні, рядок-галочка,
;   безпечний розбір чисел з полів вводу.
; =====================================================================

hoverBtns := Map()    ; hwnd → Map(ctrl, normalBg, hoverBg, active)

; Безпечний парсинг цілого числа з поля вводу - якщо там не число
; (наприклад випадково вписана літера), повертає значення за
; замовчуванням замість необробленого краху програми.
SafeInt(val, default) {
    val := Trim(val)
    if RegExMatch(val, "^-?\d+$")
        return Integer(val)
    return default
}

; Вмикає темний заголовок вікна та темні системні меню/скролбари.
SetDarkMode(hwnd) {
    try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 19, "int*", 1, "int", 4)
    try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "int", 20, "int*", 1, "int", 4)
    try DllCall("uxtheme\135", "Int", 2)
    try DllCall("uxtheme\135", "Int", 1)
}

; ---------------------------------------------------------------------
;               ЕФЕКТ НАВЕДЕННЯ ДЛЯ КНОПОК (Text-контроли)
; ---------------------------------------------------------------------
; Кнопки в біндері — це Text-контроли з рамкою. HoverBtn реєструє такий
; контрол, і при наведенні миші його фон змінюється на hoverBg.
HoverBtn(ctrl, normalBg := "333333", hoverBg := "1A3A6A") {
    global hoverBtns
    hoverBtns[ctrl.Hwnd] := Map("ctrl", ctrl, "normalBg", normalBg, "hoverBg", hoverBg, "active", false)
}

; Змінює "спокійний" колір кнопки (так підсвічується активна вкладка).
SetHoverBtnBg(ctrl, normalBg) {
    global hoverBtns
    if !hoverBtns.Has(ctrl.Hwnd)
        return
    info := hoverBtns[ctrl.Hwnd]
    info["normalBg"] := normalBg
    if !info["active"] {
        try ctrl.Opt("Background" normalBg)
        try DllCall("InvalidateRect", "Ptr", ctrl.Hwnd, "Ptr", 0, "Int", 1)
    }
}

; Забуває всі кнопки вікна, яке закривається (щоб у Map не лишались
; посилання на знищені контроли).
ForgetHoverBtns(guiHwnd) {
    global hoverBtns
    dead := []
    for h, info in hoverBtns {
        try {
            if (info["ctrl"].Gui.Hwnd = guiHwnd)
                dead.Push(h)
        } catch {
            dead.Push(h)
        }
    }
    for h in dead
        hoverBtns.Delete(h)
}

; Скидає підсвічування всіх кнопок крім виключення (або всіх, якщо exceptHwnd = 0)
_ResetAllHoverBtns(exceptHwnd := 0) {
    global hoverBtns
    for h, info in hoverBtns {
        if (h = exceptHwnd)
            continue
        if info["active"] {
            try info["ctrl"].Opt("Background" info["normalBg"])
            try DllCall("InvalidateRect", "Ptr", h, "Ptr", 0, "Int", 1)
            info["active"] := false
        }
    }
}

_BtnMouseMove(wParam, lParam, msg, hwnd) {
    global hoverBtns
    if !hoverBtns.Has(hwnd) {
        ; Курсор над іншим вікном — скидаємо всі активні кнопки
        _ResetAllHoverBtns()
        return
    }
    ; Скидаємо всі інші кнопки перед підсвічуванням поточної
    _ResetAllHoverBtns(hwnd)
    info := hoverBtns[hwnd]
    if !info["active"] {
        try {
            info["ctrl"].Opt("Background" info["hoverBg"])
        } catch {
            hoverBtns.Delete(hwnd)   ; контрол уже знищено
            return
        }
        DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 1)
        info["active"] := true
        ; Просимо WM_MOUSELEAVE, коли курсор покине контрол
        tmeSize := (A_PtrSize = 8) ? 24 : 16      ; sizeof(TRACKMOUSEEVENT)
        tme := Buffer(tmeSize, 0)
        NumPut("UInt", tmeSize, tme, 0)
        NumPut("UInt", 2, tme, 4)                 ; TME_LEAVE
        NumPut("Ptr", hwnd, tme, 8)
        DllCall("TrackMouseEvent", "Ptr", tme)
    }
}

_BtnMouseLeave(wParam, lParam, msg, hwnd) {
    global hoverBtns
    if !hoverBtns.Has(hwnd)
        return
    info := hoverBtns[hwnd]
    try info["ctrl"].Opt("Background" info["normalBg"])
    try DllCall("InvalidateRect", "Ptr", hwnd, "Ptr", 0, "Int", 1)
    info["active"] := false
}

; Додає кнопку в стилі біндера (темний Text з рамкою + підсвітка).
AddBtn(g, opts, text, onClick := 0) {
    b := g.Add("Text", opts " Background333333 Center +0x200 Border", text)
    b.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    if onClick
        b.OnEvent("Click", onClick)
    HoverBtn(b)
    return b
}

; Рядок "галочка + підпис". Стандартний Checkbox у темній темі малює
; підпис чорним, тому підпис — окремий Text, клік по ньому теж перемикає.
; onChange(value) викликається з новим значенням (0/1).
; Повертає Map("cb", чекбокс, "lbl", підпис).
AddCheckRow(g, x, y, w, text, checked, onChange) {
    cb  := g.Add("Checkbox", "x" x " y" (y + 2) " w16 h16" (checked ? " Checked" : ""))
    lbl := g.Add("Text", "x" (x + 22) " y" y " w" (w - 22), text)
    cb.OnEvent("Click", (c, *) => onChange(c.Value))
    lbl.OnEvent("Click", (*) => (cb.Value := !cb.Value, onChange(cb.Value)))
    return Map("cb", cb, "lbl", lbl)
}

; Кнопка вибору клавіші: клік → натисни потрібну комбінацію (Ctrl/Alt/Shift + клавіша).
; Esc — скасувати, Backspace — очистити (клавіша вимкнена).
; Значення у форматі binds.txt: "F9", "Shift+F9", "Ctrl+SC027" (SC — літери
; й розділові знаки, щоб працювало на будь-якій розкладці).
; onSet(newKey) викликається після вибору; якщо поверне false — вибір не приймається.
; Повертає Map("btn", кнопка, "set", функція(key) — показати значення без onSet).
AddKeyPicker(g, opts, current, onSet) {
    st := Map("key", current, "busy", false, "got", 0)
    b := AddBtn(g, opts, KeyPickerLabel(current))
    b.OnEvent("Click", Pick)

    Pick(*) {
        if st["busy"]
            return
        st["busy"] := true
        b.Value := "натисни клавішу…"
        got := st["got"] := Map("vk", 0, "sc", 0, "mods", "", "held", Map())
        ih := InputHook("L0 T10")
        ih.KeyOpt("{All}", "N S")          ; S — натискання не йдуть у вікна
        ih.OnKeyDown := KeyDown
        ih.OnKeyUp := KeyUp
        ih.Start()
        ih.Wait()
        st["busy"] := false
        if !got["vk"] {                                  ; тайм-аут
            b.Value := KeyPickerLabel(st["key"])
            return
        }
        name := KeyPickerName(got["vk"], got["sc"])
        if (name = "Escape") {
            b.Value := KeyPickerLabel(st["key"])
            return
        }
        newKey := (name = "Backspace") ? "" : got["mods"] name
        if (newKey != st["key"]) && (onSet(newKey) = false) {
            b.Value := KeyPickerLabel(st["key"])
            return
        }
        st["key"] := newKey
        b.Value := KeyPickerLabel(newKey)
    }

    ; Модифікатори теж придушені (S), тож GetKeyState їх не бачить —
    ; рахуємо затиснуті самі.
    KeyDown(ih, vk, sc) {
        got := st["got"]
        if (modName := KeyPickerMod(vk)) {
            got["held"][modName] := true                     ; самі модифікатори — чекаємо далі
            return
        }
        m := ""
        for name in ["Ctrl", "Alt", "Shift", "Win"]
            m .= got["held"].Has(name) ? name "+" : ""
        got["vk"] := vk, got["sc"] := sc, got["mods"] := m
        ih.Stop()
    }

    KeyUp(ih, vk, sc) {
        if (modName := KeyPickerMod(vk)) && st["got"]["held"].Has(modName)
            st["got"]["held"].Delete(modName)
    }

    return Map("btn", b, "set", (k) => (st["key"] := k, b.Value := KeyPickerLabel(k)))
}

KeyPickerLabel(k) => (k = "") ? "— немає —" : k

KeyPickerMod(vk) {
    switch vk {
        case 0x11, 0xA2, 0xA3: return "Ctrl"
        case 0x12, 0xA4, 0xA5: return "Alt"
        case 0x10, 0xA0, 0xA1: return "Shift"
        case 0x5B, 0x5C:       return "Win"
    }
    return ""
}

; Назва клавіші: цифри й латинські літери — як є, решта символьних
; клавіш — скан-кодом (SC027 = ";" / "Ж"), іменовані — як у AHK (F9, Numpad1...).
KeyPickerName(vk, sc) {
    if (vk >= 0x30 && vk <= 0x39) || (vk >= 0x41 && vk <= 0x5A)
        return Chr(vk)
    if (vk >= 0xBA && vk <= 0xE2)
        return Format("SC{:03X}", sc)
    name := GetKeyName(Format("vk{:x}sc{:x}", vk, sc))
    if (name = "") || (StrLen(name) = 1 && Ord(name) > 127)
        return Format("SC{:03X}", sc)
    return name
}
