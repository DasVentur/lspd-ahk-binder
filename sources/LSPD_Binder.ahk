#Requires AutoHotkey v2.0
#SingleInstance Force

; =====================================================================
;                          LSPD Binder
; =====================================================================
; Головний файл: запуск, трей-меню, підключення модулів.
; Сама логіка розкладена по файлах у папці lib\:
;   lib\config.ahk       — папка config\, settings.ini, профіль, {змінні}
;   lib\binds.ahk        — binds.txt, гарячі клавіші, виконання біндів, меню вибору
;   lib\images.ahk       — бінди-картинки (завантаження, кеш, показ поверх гри)
;   lib\bodycam.ahk      — нагадування про боді-камеру (Quant RP)
;   lib\quotes.ahk       — «ялинки» на правий Alt + Б / Ю
;   lib\hr_reports.ahk   — меню кадрових звітів у Discord, вкладка "Кадрові звіти"
;   lib\recruitment.ahk  — режим "Набір": розклад хвиль, плашка, /d і /gov, скріни
;   lib\editor.ahk       — вкладка "Бінди" (редактор біндів)
;   lib\main_window.ahk  — головне вікно з вкладками, "Профіль", "Загальне"
;   lib\help.ahk         — вікно довідки
;   lib\ui_common.ahk    — спільні елементи інтерфейсу (кнопки, темна тема)
; Компілюється в один LSPD_Binder.exe (Ahk2Exe сам підтягує всі #Include).
;
; Файли користувача (поруч із exe):
;   config\binds.txt, config\settings.ini, config\cache\
;
; Якщо в грі не спрацьовує відправка клавіш — зміни SendMode нижче на "Event".
; =====================================================================

if not A_IsAdmin {
    try Run '*RunAs "' A_ScriptFullPath '"'
    ExitApp
}

#UseHook
InstallKeybdHook()
InstallMouseHook()
SendMode "Input"
SetWorkingDir A_ScriptDir

#Include lib\ui_common.ahk
#Include lib\config.ahk
#Include lib\images.ahk
#Include lib\binds.ahk
#Include lib\bodycam.ahk
#Include lib\armor.ahk
#Include lib\timers.ahk
#Include lib\quotes.ahk
#Include lib\hr_reports.ahk
#Include lib\recruitment.ahk
#Include lib\editor.ahk
#Include lib\main_window.ahk
#Include lib\help.ahk

; ---------------------------------------------------------------------
;                               ЗАПУСК
; ---------------------------------------------------------------------
InitConfig()          ; папка config\, перенесення старих файлів, settings.ini
EnsureBindsFile()     ; config\binds.txt (зі шаблону, якщо його ще немає)

binds := ParseBinds(BindsFile)
PruneOrphanedCache(binds)
if (binds.Length = 0)
    TrayTip("У binds.txt немає жодного бінда. Додай їх у вікні біндера.", "LSPD Binder")

; --- трей-меню ---
suspendLabel := "⏹️ Призупинити біндер"
A_TrayMenu.Delete()
A_TrayMenu.Add("Відкрити біндер", (*) => OpenMainWindow())
A_TrayMenu.Default := "Відкрити біндер"
A_TrayMenu.Add(suspendLabel, ToggleSuspend)
A_TrayMenu.Add()
A_TrayMenu.Add("Довідка", OpenHelpWindow)
A_TrayMenu.Add("Перезавантажити бінди та налаштування", ReloadBinds)
A_TrayMenu.Add(BODYCAM_TRAY, ToggleShiftWatch)
A_TrayMenu.Add(ARMOR_TRAY, ToggleArmorWatch)
A_TrayMenu.Add(TIMERS_TRAY, ResetAllTimers)
A_TrayMenu.Add("Відкрити папку config", (*) => Run('explorer.exe "' ConfigDir '"'))
A_TrayMenu.Add()
A_TrayMenu.Add("❌ Закрити біндер", (*) => ExitApp())
A_TrayMenu.Add()
A_TrayMenu.Add("by @dasventur (Discord)", (*) => "")
A_TrayMenu.Disable("by @dasventur (Discord)")

OnMessage(0x404, TrayClick)
OnMessage(0x200, _BtnMouseMove)   ; WM_MOUSEMOVE
OnMessage(0x2A3, _BtnMouseLeave)  ; WM_MOUSELEAVE

ApplyKeyGroups(binds)
InitShiftWatch()
InitArmorWatch()
ApplyTimerHotkey()
ApplyQuotes()
ApplyHrReports()
ApplyRecruitHotkeys()
RestoreRecruitState()
RestoreTimerState()
SetTimer(BgAlertTick, 1000)   ; тихий звук, поки GTA не у фокусі (timers.ahk)

if CfgBool("General.open_on_start")
    SetTimer(OpenMainWindow, -1)

; --- Захист від "тухнення" біндера ---
; Windows мовчки знімає клавіатурний/мишачий хук, якщо програма не встигла
; вчасно відповісти (буває, коли гра вантажить процесор на 100%). Після цього
; бінди перестають реагувати, а перереєстрація хоткеїв не допомагає.
; Тому: підвищений пріоритет + регулярне перевстановлення хуків.
try ProcessSetPriority("AboveNormal")
SetTimer(RefreshHooks, 10000)

; ---------------------------------------------------------------------
;                         ДРІБНІ ФУНКЦІЇ ЗАПУСКУ
; ---------------------------------------------------------------------
TrayClick(wParam, lParam, msg, hwnd) {
    if (lParam = 0x202)   ; WM_LBUTTONUP — ЛКМ по іконці відкриває вікно
        SetTimer(OpenMainWindow, -1)
}

ToggleSuspend(*) {
    global suspendLabel, editorBtnSuspend
    Suspend(-1)
    newLabel := A_IsSuspended ? "▶️ Відновити біндер" : "⏹️ Призупинити біндер"
    A_TrayMenu.Rename(suspendLabel, newLabel)
    suspendLabel := newLabel
    if IsObject(editorBtnSuspend)
        try editorBtnSuspend.Text := newLabel
}

RefreshHooks(*) {
    global bindBusy
    if bindBusy   ; не чіпаємо хук посеред виконання бінда
        return
    try InstallKeybdHook(true, true)
    try InstallMouseHook(true, true)
}

; Еталони для нагадування про боді-камеру вбудовуються в exe.
; FileInstall лежить тут, у головному файлі, бо Ahk2Exe шукає файли
; відносно папки головного скрипта (sources\templates\...).
InstallShiftTemplates(dir) {
    FileInstall("templates\shift_start.png", dir "\shift_start.png", 1)
    FileInstall("templates\shift_end.png", dir "\shift_end.png", 1)
    FileInstall("templates\bodycam_on.png", dir "\bodycam_on.png", 1)
}
