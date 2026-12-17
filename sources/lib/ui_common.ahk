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
