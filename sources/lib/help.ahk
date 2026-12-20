; =====================================================================
;   help.ahk — вікно довідки (3 сторінки, кнопки "Назад/Вперед").
; =====================================================================

OpenHelpWindow(*) {
    static helpGui := 0
    if (IsObject(helpGui)) {
        try {
            helpGui.Show()
            return
        }
    }

    helpGui := Gui("+Resize", "LSPD Binder | Довідка")
    SetDarkMode(helpGui.Hwnd)
    helpGui.BackColor := "191919"
    helpGui.OnEvent("Close", (*) => (helpGui := 0))

    page1Ctrls := []
    page2Ctrls := []
    page3Ctrls := []
    curPage := 1

    ; --- Заголовок (Завжди видимий) ---
    helpGui.SetFont("s15 Bold cAFAFAF q5", "Segoe UI")
    helpGui.Add("Text", "x20 y16 w680", "Довідка LSPD Binder")
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    helpGui.Add("Text", "x20 y44 w680", "Бінди зберігаються в config\binds.txt, профіль і опції — в config\settings.ini (папка config поруч із програмою).")
    helpGui.Add("Text", "x20 y68 w680 h1 0x10")

    ; ================= СТОРІНКА 1 =================
    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y76", "🎹  Де взяти назви клавіш"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y96 w680", "Натисни на посилання — відкриється офіційний список AutoHotkey v2:"))
    page1Ctrls.Push(helpGui.Add("Link", "x20 y112 w680 cAFAFAF", "<a href=" Chr(34) "https://www.autohotkey.com/docs/v2/KeyList.htm" Chr(34) ">https://www.autohotkey.com/docs/v2/KeyList.htm</a>"))
    page1Ctrls.Push(helpGui.Add("Text", "x20 y132 w680", "Приклади назв:   F1..F12   Enter   Tab   Escape   Space   Backspace   Delete`nInsert   Home   End   Left   Right   Up   Down`nNumpad0..Numpad9   NumpadEnter   NumpadDot`nLButton   RButton   MButton   A..Z   0..9"))

    page1Ctrls.Push(helpGui.Add("Text", "x20 y200 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y208", "⚡  Бінд-Дія — послідовність кроків"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y228 w340", "Формат запису в binds.txt:"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Courier New")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y244 w340", "[клавіша] Назва (опц.)`n(кд_мс)            `; кд за замовч. 1000 мс`nKEY назва_клавіші  `; скрипт тисне клавішу`nTEXT " Chr(34) "текст" Chr(34) "      `; вставляє текст`nWAIT мілісекунди   `; пауза між кроками`nTIMER 5:00 " Chr(34) "Назва" Chr(34) "  `; таймер; кроки після — по клавіші"))

    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x380 y228 w320", "Приклад (складний):"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Courier New")
    page1Ctrls.Push(helpGui.Add("Text", "x380 y244 w320", "[F7]`n(3000)`nKEY Enter`nTEXT " Chr(34) "/me арештовує підозрюваного" Chr(34) "`nKEY Enter`nWAIT 500`nKEY U`nTEXT " Chr(34) "Оформлюю протокол, зачекайте" Chr(34) "`nKEY Enter"))

    page1Ctrls.Push(helpGui.Add("Text", "x20 y396 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y404", "⌨️➕  Комбінації клавіш"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page1Ctrls.Push(helpGui.Add("Text", "x20 y424 w680",
    (
        "Працює і в KEY-кроках, і як клавіша АКТИВАЦІЇ бінда: [Ctrl+F6] Назва, KEY Ctrl+V, KEY Alt+F4.`n"
        "Модифікатори: Ctrl (або Control), Alt, Shift, Win (або Windows) - регістр не важливий.`n"
        "Клавіші [ ] `; також можна використовувати як частину комбінації (напр. KEY Ctrl+[)."
    )))

    ; ================= СТОРІНКА 2 =================
    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y76", "🖼️  Бінд-Картинка — зображення поверх гри"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y96 w340", "Формат запису в binds.txt:"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Courier New")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y112 w340", "[клавіша] Назва (опц.)`nIMG " Chr(34) "пряме посилання на картинку" Chr(34) "`n(x, y)            `; позиція на екрані`n(x, y, opacity, scale)   `; прозорість (0-255) та масштаб %"))

    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x380 y96 w320", "Параметри:"))
    page2Ctrls.Push(helpGui.Add("Text", "x380 y112 w320", "x, y — відступ у пікселях від лівого`nверхнього кута екрана.`nopacity — прозорість (255=повна, 0=невид).`nscale — масштаб (100=оригінал, 50=половина).`nПовторне натискання ховає картинку.`nКлавіша Esc закриває всі картинки одразу."))

    page2Ctrls.Push(helpGui.Add("Text", "x20 y210 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y220", "⚠️  Важливо про фон картинки"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y240 w680", "Скрипт робить ЧОРНИЙ (#000000) колір прозорим — він буде невидимий поверх гри.`nЯкщо фон білий або інший — він залишиться видимим."))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y290", "📋  Декілька біндів на одну клавішу"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y310 w680", "Якщо призначити кілька біндів на одну клавішу, при її натисканні з'явиться зручне меню вибору.`nБінди активуються відповідними цифрами на клавіатурі від 1 до 9, а 10-й бінд — цифрою 0.`nМаксимальна кількість біндів на одну клавішу — 10. Решта відображатись не буде."))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y380", "🛑  Екстрена зупинка бінда"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y400 w680", "Якщо бінд-дія (наприклад, довга відігровка з паузами) вже виконується, натискання клавіші Esc моментально зупинить її роботу.`nEsc також закриває всі відкриті меню вибору та картинки."))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y470", "⌨️  Про перехоплення клавіш"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page2Ctrls.Push(helpGui.Add("Text", "x20 y490 w680", "✅ Галочка «Не перехоплювати» (або ~ перед клавішею): бінд спрацює, і гра ТЕЖ отримає цю клавішу.`n❌ Без галочки «Не перехоплювати» (без ~): бінд спрацює, але гра НЕ отримає натискання цієї клавіші."))

    ; ================= СТОРІНКА 3 =================
    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y76", "🛠️  Вбудований редактор біндів"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y96 w680", "Програма має зручний графічний редактор для налаштування біндів (вкладка «Бінди»).`nКоли відкрито будь-яке вікно біндера, ваші ігрові бінди тимчасово вимикаються, щоб не заважати вільно друкувати та редагувати текст (без конфліктів із гарячими клавішами)."))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y150", "Гарячі клавіші редактора:"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y170 w680", "• Ctrl+C та Ctrl+V (або кнопка Дублювати) — швидке копіювання та вставлення вибраного бінду.`n• Del — видалення бінду. У віконці підтвердження можна поставити галочку «Запам'ятати мій вибір».`n• Ctrl+Z та Ctrl+Y — скасування (Undo) та повторення (Redo) дій. Зберігає до 50 останніх змін."))

    page3Ctrls.Push(helpGui.Add("Text", "x20 y240 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y250", "👤  Профіль і змінні в біндах"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y270 w680", "У TEXT-кроках можна писати змінні — біндер підставляє їх у момент натискання:`n{name} — ім'я персонажа, {badge} — жетон, {dept} — відділ, {rank} — посада, {discord} — Discord ID,`n{date} — дата (дд.мм.рррр), {time} — час (гг:хх), {timesec} — з секундами, {datetime} — дата й час, {weekday} — день тижня.`nЗначення задаються у вкладці «Профіль». Змінив там — змінилось у всіх біндах."))
    helpGui.SetFont("s9 Norm cAFAFAF", "Courier New")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y350 w680", "TEXT " Chr(34) "/do Жетон: [LSPD | {dept} | {name} | {badge}]." Chr(34)))

    page3Ctrls.Push(helpGui.Add("Text", "x20 y380 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y390", "⚙️  Файл settings.ini"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y410 w680", "Профіль і опції лежать у config\settings.ini — біля кожного рядка є коментар, що він означає.`nФайл можна правити Блокнотом; після цього: вкладка «Загальне» → «Перечитати файли».`nЯкщо файл видалити, біндер створить новий зі значеннями за замовчуванням."))

    page3Ctrls.Push(helpGui.Add("Text", "x20 y470 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y480", "📝  Кадрові звіти та «ялинки»"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y500 w680", "У Discord: Ctrl + `; (Ctrl + Ж) → меню твоїх шаблонів → цифра. Шаблонів скільки завгодно (прийняття, підвищення,`nзвільнення, догани...), у меню — перші 10. Змінні: {cursor} — курсор, {sign} — підпис, {link} — скопійоване посилання.`nРедагуються у вкладці «Кадрові звіти» (файл config\reports.txt). «Звіт про набір» сам підставить хвилі, дату, прийнятих і скріни. «Ялинки»: права Alt + Б → «, права Alt + Ю → »."))

    page3Ctrls.Push(helpGui.Add("Text", "x20 y560 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y570", "📢  Набір через державну хвилю"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y590 w680", "Вкладка «Набір»: обери набір зі списку (за часом перевірки хвилі, на 4 год уперед) → «Почати набір». Хвиль завжди 3.`nПоверх гри — плашка з відліком. F9 — виконати етап, Shift+F9 — пропустити, Ctrl+F9 двічі — стоп (клавіші міняються у вкладці).`nПоки йде набір, «➕ Ще набір» — додати наступний: етапи йдуть в одній черзі. Скріни після /gov — у папку «Набори».`nТексти етапів — config\recruitment.txt."))

    page3Ctrls.Push(helpGui.Add("Text", "x20 y666 w680 h1 0x10"))

    helpGui.SetFont("s10 Bold cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y676", "🦺  Бронежилет"))
    helpGui.SetFont("s9 Norm cAFAFAF", "Segoe UI")
    page3Ctrls.Push(helpGui.Add("Text", "x20 y696 w680", "Лише на зміні: коли рядки над мінімапою видно і бронік нижче порогу (або не вдягнутий) — рамка навколо правого рядка. КД на вдягання —`nгорить рівно, після КД перші секунди мигає сильно, далі — звично. Увімкнення, поріг (80) і клавіша вкл/викл — «Загальне»."))

    ; ================= НАВІГАЦІЯ =================
    helpGui.SetFont("s9 Bold cAFAFAF", "Segoe UI")
    btnClose := helpGui.Add("Text", "x20 y540 w120 h30 vHelpBtnClose Background333333 Center +0x200 Border", "❌ Закрити")

    lblPage := helpGui.Add("Text", "x220 y545 w280 Center c888888 vHelpLblPage Background191919", "Сторінка 1 з 3")

    btnPrev := helpGui.Add("Text", "x440 y540 w120 h30 vHelpBtnPrev Background333333 Center +0x200 Border", "← Назад")
    btnNext := helpGui.Add("Text", "x580 y540 w120 h30 vHelpBtnNext Background333333 Center +0x200 Border", "Вперед →")

    btnClose.OnEvent("Click", (*) => helpGui.Destroy())
    HoverBtn(btnClose)
    HoverBtn(btnPrev)
    HoverBtn(btnNext)

    UpdatePage(pageNum) {
        curPage := pageNum
        lblPage.Value := "Сторінка " pageNum " з 3"
        for c in page1Ctrls
            c.Visible := (pageNum = 1)
        for c in page2Ctrls
            c.Visible := (pageNum = 2)
        for c in page3Ctrls
            c.Visible := (pageNum = 3)

        btnPrev.Visible := (pageNum > 1)
        btnNext.Visible := (pageNum < 3)
        DllCall("InvalidateRect", "Ptr", helpGui.Hwnd, "Ptr", 0, "Int", 1)
    }

    btnPrev.OnEvent("Click", (*) => UpdatePage(curPage - 1))
    btnNext.OnEvent("Click", (*) => UpdatePage(curPage + 1))

    UpdatePage(1) ; Initial state

    helpGui.OnEvent("Size", HelpGuiResize)
    HelpGuiResize(thisGui, minMax, width, height) {
        if (minMax = -1)
            return
        try thisGui["HelpBtnClose"].Move(20, height - 50)
        try thisGui["HelpLblPage"].Move(width // 2 - 140, height - 45)
        try thisGui["HelpBtnPrev"].Move(width - 280, height - 50)
        try thisGui["HelpBtnNext"].Move(width - 140, height - 50)
    }

    helpGui.Show("w720 h800")
}
