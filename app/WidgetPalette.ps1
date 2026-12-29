# Encoding: UTF-8 with BOM.
# Colour palette for the modern card UI. Pure RGB triples so both themes can
# be checked offline without touching System.Drawing.

function ConvertTo-WidgetTheme {
    param([string]$Value, [string]$Default = 'dark')
    $text = ([string]$Value).Trim().ToLowerInvariant()
    if ($text -eq 'light') { return 'light' }
    if ($text -eq 'dark') { return 'dark' }
    return $Default
}

function Get-WidgetPalette {
    param([string]$Theme)
    if ((ConvertTo-WidgetTheme $Theme) -eq 'light') {
        return @{
            Text         = @(22, 28, 42)
            Muted        = @(92, 102, 122)
            Dim          = @(134, 144, 164)
            Background   = @(243, 246, 251)
            HeaderBg     = @(235, 240, 248)
            Card         = @(255, 255, 255)
            CardHover    = @(248, 250, 255)
            CardBorder   = @(221, 228, 240)
            WindowBorder = @(204, 214, 230)
            Divider      = @(228, 233, 242)
            Field        = @(238, 242, 249)
            Track        = @(228, 233, 243)
            Button       = @(234, 239, 248)
            ButtonHover  = @(218, 227, 242)
            Accent       = @(59, 130, 246)
            AccentAlt    = @(124, 58, 237)
            BadgeBg      = @(232, 239, 252)
            Danger       = @(220, 53, 69)
            ErrorText    = @(185, 42, 54)
            Link         = @(29, 104, 216)
            Success      = @(16, 152, 100)
            Warning      = @(202, 130, 12)
            Ok               = @(16, 163, 120)
            ResetBadgeText   = @(112, 122, 142)
            ResetBadgeBg     = @(234, 239, 248)
            ResetBadgeBorder = @(214, 222, 236)
        }
    }
    return @{
        Text         = @(238, 242, 250)
        Muted        = @(148, 160, 184)
        Dim          = @(102, 114, 138)
        Background   = @(17, 20, 29)
        HeaderBg     = @(22, 26, 38)
        Card         = @(26, 31, 45)
        CardHover    = @(32, 38, 55)
        CardBorder   = @(43, 51, 72)
        WindowBorder = @(50, 60, 84)
        Divider      = @(36, 43, 61)
        Field        = @(32, 38, 54)
        Track        = @(39, 46, 66)
        Button       = @(35, 42, 60)
        ButtonHover  = @(48, 57, 81)
        Accent       = @(79, 140, 255)
        AccentAlt    = @(167, 139, 250)
        BadgeBg      = @(36, 45, 68)
        Danger       = @(248, 113, 113)
        ErrorText    = @(252, 142, 138)
        Link         = @(122, 180, 255)
        Success      = @(52, 211, 153)
        Warning      = @(251, 191, 36)
        Ok               = @(52, 211, 153)
        ResetBadgeText   = @(142, 154, 178)
        ResetBadgeBg     = @(33, 39, 54)
        ResetBadgeBorder = @(50, 60, 82)
    }
}

function Get-WidgetProviderAccent {
    param([string]$Kind, [string]$Theme = 'dark')
    $isLight = ((ConvertTo-WidgetTheme $Theme) -eq 'light')
    $k = ([string]$Kind).Trim().ToLowerInvariant()
    switch ($k) {
        'deepseek'    { return $(if ($isLight) { @(37, 99, 235) }  else { @(79, 140, 255) }) }
        'workbuddy'   { return $(if ($isLight) { @(13, 148, 136) } else { @(45, 212, 191) }) }
        'codex'       { return $(if ($isLight) { @(16, 150, 108) } else { @(52, 211, 153) }) }
        'gemini'      { return $(if ($isLight) { @(124, 58, 237) } else { @(167, 139, 250) }) }
        'claude'      { return $(if ($isLight) { @(217, 119, 6) }  else { @(251, 146, 60) }) }
        'cursor'      { return $(if ($isLight) { @(71, 85, 105) }  else { @(148, 163, 184) }) }
        'kimi'        { return $(if ($isLight) { @(14, 116, 144) } else { @(56, 189, 248) }) }
        'grok'        { return $(if ($isLight) { @(51, 65, 85) }   else { @(203, 213, 225) }) }
        'openrouter'  { return $(if ($isLight) { @(79, 70, 229) }  else { @(129, 140, 248) }) }
        'glm'         { return $(if ($isLight) { @(2, 132, 199) }  else { @(56, 189, 248) }) }
        'copilot'     { return $(if ($isLight) { @(109, 40, 217) } else { @(192, 132, 252) }) }
        'cline'       { return $(if ($isLight) { @(219, 39, 119) } else { @(244, 114, 182) }) }
        'commandcode' { return $(if ($isLight) { @(21, 128, 61) }  else { @(74, 222, 128) }) }
        default       { return $(if ($isLight) { @(59, 130, 246) } else { @(96, 165, 250) }) }
    }
}