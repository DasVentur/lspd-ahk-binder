; =====================================================================
;   quotes.ahk — «ялинки» з клавіатури.
; =====================================================================
;   Права Alt + клавіша коми   (SC033, на укр. розкладці "б") →  «
;   Права Alt + клавіша крапки (SC034, на укр. розкладці "ю") →  »
; Працює в будь-якій програмі. Вмикається галочкою у вкладці "Загальне"
; або в settings.ini: [General] quotes=1.
; Символ * у хоткеї — "спрацювати, навіть якщо Windows вважає праву Alt
; за AltGr (Ctrl+Alt)".
; =====================================================================

QUOTES_KEYS := [["*>!SC033", "«"], ["*>!SC034", "»"]]

; Вмикає або вимикає хоткеї «» відповідно до settings.ini.
ApplyQuotes() {
    on := CfgBool("General.quotes") ? "On" : "Off"
    HotIf()   ; без умови — працюють у всіх вікнах
    for pair in QUOTES_KEYS
        try Hotkey(pair[1], MakeQuoteHandler(pair[2]), on)
}

MakeQuoteHandler(ch) {
    ; один і той самий об'єкт на символ, щоб повторний Hotkey() лише
    ; вмикав/вимикав уже створений хоткей
    static cache := Map()
    if !cache.Has(ch)
        cache[ch] := (*) => SendText(ch)
    return cache[ch]
}

SetQuotes(on) {
    SetCfg("General.quotes", on ? 1 : 0)
    ApplyQuotes()
}
