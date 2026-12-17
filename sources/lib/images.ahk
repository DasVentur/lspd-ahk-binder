; =====================================================================
;   images.ahk — бінди-картинки: завантаження в кеш, перевірка, показ
;   поверх гри через GDI+ (справжня прозорість PNG, якісне масштабування).
; =====================================================================

imageGuis    := Map()   ; клавіша → Gui відкритої картинки
imageGuiUrls := Map()   ; клавіша → url картинки, яка зараз відкрита на цій клавіші

; ---------------------------------------------------------------------
;                  ВИЗНАЧЕННЯ ТИПУ ФАЙЛУ ЗА СИГНАТУРОЮ
; ---------------------------------------------------------------------
DetectFileType(path) {
    try {
        f := FileOpen(path, "r")
        if !f
            return "unknown"
        buf := Buffer(12, 0)
        f.RawRead(buf, 12)
        f.Close()
    } catch {
        return "unknown"
    }

    b0 := NumGet(buf, 0, "UChar")
    b1 := NumGet(buf, 1, "UChar")
    b2 := NumGet(buf, 2, "UChar")
    b3 := NumGet(buf, 3, "UChar")

    if (b0 = 0x89 && b1 = 0x50 && b2 = 0x4E && b3 = 0x47)
        return "png"
    if (b0 = 0xFF && b1 = 0xD8)
        return "jpeg"
    if (b0 = 0x47 && b1 = 0x49 && b2 = 0x46)
        return "gif"
    if (b0 = 0x52 && b1 = 0x49 && b2 = 0x46 && b3 = 0x46)
        return "webp"
    if (b0 = 0x3C)
        return "html"
    return "unknown"
}

IsValidImage(path) {
    t := DetectFileType(path)
    return (t = "png" || t = "jpeg" || t = "gif" || t = "webp")
}

; ---------------------------------------------------------------------
;          КЕШ КАРТИНОК (config\cache): ІМ'Я ФАЙЛУ ЗАЛЕЖИТЬ ВІД URL
; ---------------------------------------------------------------------
; Інший URL = інший файл, той самий URL = той самий файл (кеш працює).
CacheFileName(url) {
    h := 5381
    Loop Parse, url
        h := (h * 33 + Ord(A_LoopField)) & 0xFFFFFFFF
    return "cache_" Format("{:08X}", h) ".png"
}

; Прибирає файли кешу, які не належать жодному з поточних IMG-біндів.
PruneOrphanedCache(list) {
    keep := Map()
    for b in list {
        if (b.type = "image")
            keep[CacheFileName(b.url)] := true
    }
    Loop Files, CacheDir "\cache_*.png" {
        if !keep.Has(A_LoopFileName)
            try FileDelete(A_LoopFileFullPath)
    }
}

DownloadAndValidate(url, localPath, key) {
    ToolTip("Завантажую картинку...")
    try {
        Download(url, localPath)
    } catch as e {
        ToolTip("Помилка завантаження: " e.Message)
        SetTimer(() => ToolTip(), -2500)
        return false
    }
    ToolTip()

    if !FileExist(localPath) || FileGetSize(localPath) = 0 {
        ToolTip("Файл картинки порожній - перевір посилання в бінді")
        SetTimer(() => ToolTip(), -3000)
        try FileDelete(localPath)
        return false
    }

    if !IsValidImage(localPath) {
        detected := DetectFileType(localPath)
        preview := ""
        try {
            f := FileOpen(localPath, "r")
            preview := f.Read(300)
            f.Close()
        }
        try FileDelete(localPath)
        MsgBox(
            "Посилання для [" key "] не віддає картинку напряму.`n"
            "Сервер повернув: " (detected = "html" ? "HTML-сторінку (можливо захист від гарячого лінкування)" : "невідомі дані") ".`n`n"
            "Початок відповіді:`n" preview,
            "Проблема з картинкою",
            "Icon!"
        )
        return false
    }
    return true
}

; ---------------------------------------------------------------------
;                              GDI+
; ---------------------------------------------------------------------
; Картинки з альфа-каналом показуються з їхньою прозорістю як є.
; Картинки БЕЗ прозорості: чорний (#000000) = прозорий.
GdipStartup() {
    static token := 0
    if token
        return token
    DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
    si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("UInt", 1, si, 0)
    tok := 0
    if DllCall("gdiplus\GdiplusStartup", "Ptr*", &tok, "Ptr", si, "Ptr", 0) != 0
        throw Error("GdiplusStartup failed")
    token := tok
    return token
}

; Чи є в картинці прозорі пікселі (перевіряємо сітку ~64x64 точок - швидко навіть для 4K)
GdipBitmapHasAlpha(pBitmap, w, h) {
    stepX := Max(1, w // 64), stepY := Max(1, h // 64)
    y := 0
    while (y < h) {
        x := 0
        while (x < w) {
            argb := 0
            DllCall("gdiplus\GdipBitmapGetPixel", "Ptr", pBitmap, "Int", x, "Int", y, "UInt*", &argb)
            if (((argb >> 24) & 0xFF) < 255)
                return true
            x += stepX
        }
        y += stepY
    }
    return false
}

ShowLayeredImage(path, x, y, opacity, scale) {
    GdipStartup()
    pBitmap := 0
    if (DllCall("gdiplus\GdipCreateBitmapFromFile", "WStr", path, "Ptr*", &pBitmap) != 0) || !pBitmap
        throw Error("GDI+ не зміг відкрити картинку")

    hdc := 0, hbm := 0, obm := 0, G := 0, ia := 0
    try {
        w := 0, h := 0
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", pBitmap, "UInt*", &w)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", pBitmap, "UInt*", &h)
        if (w = 0 || h = 0)
            throw Error("Порожня картинка")
        w2 := Max(1, Round(w * scale / 100))
        h2 := Max(1, Round(h * scale / 100))

        ; Картинка без прозорості - чорний колір робимо прозорим
        if !GdipBitmapHasAlpha(pBitmap, w, h) {
            DllCall("gdiplus\GdipCreateImageAttributes", "Ptr*", &ia)
            DllCall("gdiplus\GdipSetImageAttributesColorKeys", "Ptr", ia, "Int", 0, "Int", 1, "UInt", 0xFF000000, "UInt", 0xFF000000)
        }

        ; 32-бітний DIB (з альфою), на якому малюємо картинку
        bi := Buffer(40, 0)
        NumPut("UInt", 40, bi, 0), NumPut("Int", w2, bi, 4), NumPut("Int", -h2, bi, 8)
        NumPut("UShort", 1, bi, 12), NumPut("UShort", 32, bi, 14)
        hdc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
        bits := 0
        hbm := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", bi, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        if !hbm
            throw Error("CreateDIBSection failed")
        obm := DllCall("SelectObject", "Ptr", hdc, "Ptr", hbm, "Ptr")

        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdc, "Ptr*", &G)
        DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", G, "Int", 7) ; HighQualityBicubic
        DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", G, "Int", 4)   ; HighQuality
        if DllCall("gdiplus\GdipDrawImageRectRectI", "Ptr", G, "Ptr", pBitmap
            , "Int", 0, "Int", 0, "Int", w2, "Int", h2
            , "Int", 0, "Int", 0, "Int", w, "Int", h
            , "Int", 2, "Ptr", ia, "Ptr", 0, "Ptr", 0) != 0
            throw Error("GdipDrawImage failed")

        ; Layered-вікно: прозоре для кліків, не забирає фокус у гри
        myGui := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x20 +E0x80000 -DPIScale")
        myGui.Show("x" x " y" y " w" w2 " h" h2 " NA")

        pt := Buffer(8), NumPut("Int", x, pt, 0), NumPut("Int", y, pt, 4)
        sz := Buffer(8), NumPut("Int", w2, sz, 0), NumPut("Int", h2, sz, 4)
        src := Buffer(8, 0)
        op := Max(0, Min(255, opacity))
        blend := (op << 16) | (1 << 24) ; BlendOp=0, Flags=0, SourceConstantAlpha=op, AC_SRC_ALPHA
        if !DllCall("UpdateLayeredWindow", "Ptr", myGui.Hwnd, "Ptr", 0, "Ptr", pt, "Ptr", sz
            , "Ptr", hdc, "Ptr", src, "UInt", 0, "UInt*", blend, "UInt", 2) {
            myGui.Destroy()
            throw Error("UpdateLayeredWindow failed")
        }
        return myGui
    } finally {
        if G
            DllCall("gdiplus\GdipDeleteGraphics", "Ptr", G)
        if obm
            DllCall("SelectObject", "Ptr", hdc, "Ptr", obm)
        if hbm
            DllCall("DeleteObject", "Ptr", hbm)
        if hdc
            DllCall("DeleteDC", "Ptr", hdc)
        if ia
            DllCall("gdiplus\GdipDisposeImageAttributes", "Ptr", ia)
        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
    }
}

; ---------------------------------------------------------------------
;                  ПОКАЗ / ПРИХОВУВАННЯ КАРТИНКИ
; ---------------------------------------------------------------------
ToggleImageBind(b) {
    global imageGuis, imageGuiUrls
    key := b.key

    if imageGuis.Has(key) {
        sameBind := imageGuiUrls.Has(key) && (imageGuiUrls[key] = b.url)
        try imageGuis[key].Destroy()
        imageGuis.Delete(key)
        ; та сама картинка - просто ховаємо; інша з того ж меню - одразу показуємо її
        if sameBind
            return
    }

    localPath := CacheDir "\" CacheFileName(b.url)

    ; якщо кеш вже є, але биткий - видаляємо і качаємо заново
    if FileExist(localPath) && !IsValidImage(localPath)
        try FileDelete(localPath)

    if !FileExist(localPath) {
        if !DownloadAndValidate(b.url, localPath, key)
            return
    }

    scale := b.HasProp("scale") ? b.scale : 100

    ; Основний спосіб: справжня PNG-прозорість + якісне масштабування
    try {
        imageGuis[key] := ShowLayeredImage(localPath, b.x, b.y, b.opacity, scale)
        imageGuiUrls[key] := b.url
        return
    }

    ; Запасний (старий) спосіб, якщо GDI+ чомусь не спрацював
    try {
        myGui := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x20")
        myGui.MarginX := 0
        myGui.MarginY := 0
        myGui.BackColor := "000000"
        pic := myGui.Add("Picture", "x0 y0", localPath)

        if (scale != 100) {
            pic.GetPos(,, &origW, &origH)
            pic.Move(,, Round(origW * scale / 100), Round(origH * scale / 100))
        }

        myGui.Show("x" b.x " y" b.y " AutoSize NA")

        transStr := "000000"
        if (b.opacity < 255)
            transStr .= " " b.opacity
        WinSetTransColor(transStr, myGui)

        imageGuis[key] := myGui
        imageGuiUrls[key] := b.url
    } catch as e {
        ToolTip("Не вдалось показати картинку: " e.Message)
        SetTimer(() => ToolTip(), -3500)
        try FileDelete(localPath)
    }
}
