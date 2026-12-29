# Encoding: UTF-8 with BOM.
# WidgetLayout.ps1 - 现代圆角子卡片布局度量（纯函数，以 96 DPI 为 1.0）。

function ConvertTo-WidgetLayoutName {
    param($Value, [string]$Default = 'full')
    $text = ([string]$Value).Trim().ToLowerInvariant()
    if ($text -in @('full', 'compact')) { return $text }
    return $Default
}

function ConvertTo-WidgetLayoutScale {
    param($Value, [double]$Default = 1.0)
    if (-not (Test-FiniteNumber $Value)) { return $Default }
    $scale = [double]$Value
    if ($scale -le 0 -or $scale -gt 10) { return $Default }
    return $scale
}

function ConvertTo-WidgetLayoutColumns {
    param($Value, [int]$Default = 1)
    if (-not (Test-FiniteNumber $Value)) { return $Default }
    $columns = [int][Math]::Round([double]$Value)
    if ($columns -lt 1 -or $columns -gt 3) { return $Default }
    return $columns
}

function Get-WidgetLayoutMetrics {
    param(
        $Scale = 1.0,
        $Layout = 'full',
        [bool]$ShowTrend = $false,
        $Columns = 1
    )
    $scale = ConvertTo-WidgetLayoutScale $Scale 1.0
    $layout = ConvertTo-WidgetLayoutName $Layout 'full'
    $px = {
        param([double]$Value)
        return [int][Math]::Round($Value * $scale)
    }

    if ($layout -eq 'compact') {
        $metrics = @{
            Layout     = 'compact'
            ColumnGap  = (& $px 8)
            FormWidth  = (& $px 326)
            MarginX    = (& $px 10)
            ContentW   = (& $px 306)
            HeaderH    = (& $px 34)
            TopPad     = (& $px 42)
            CardGap    = (& $px 6)
            CardPadX   = (& $px 12)
            CardPadY   = (& $px 8)
            CardRadius = (& $px 10)
            RowH       = (& $px 56)
            BarInset   = (& $px 0)
            BottomPad  = (& $px 26)
            NameTop    = (& $px 7)
            NameW      = (& $px 140)
            NameH      = (& $px 20)
            PctW       = (& $px 116)
            PctH       = (& $px 24)
            BarTop     = (& $px 32)
            BarH       = (& $px 6)
            BarSeedW   = (& $px 6)
            DetailTop  = (& $px 32)
            DetailH    = (& $px 16)
            StampInset = (& $px 21)
            StampH     = (& $px 17)
            Radius     = (& $px 14)
            EdgeInset  = (& $px 20)
            TrendW     = (& $px 48)
            TrendH     = (& $px 16)
            TrendGap   = (& $px 8)
            TrendPad   = (& $px 4)
            FontName   = 9.0
            FontPct    = 13.5
            FontDualPct = 11.75
            FontDetail = 7.75
        }
    } else {
        $metrics = @{
            Layout     = 'full'
            ColumnGap  = (& $px 10)
            FormWidth  = (& $px 352)
            MarginX    = (& $px 12)
            ContentW   = (& $px 328)
            HeaderH    = (& $px 40)
            TopPad     = (& $px 50)
            CardGap    = (& $px 8)
            CardPadX   = (& $px 14)
            CardPadY   = (& $px 10)
            CardRadius = (& $px 11)
            RowH       = (& $px 82)
            BarInset   = (& $px 0)
            BottomPad  = (& $px 30)
            NameTop    = (& $px 10)
            NameW      = (& $px 154)
            NameH      = (& $px 22)
            PctW       = (& $px 124)
            PctH       = (& $px 28)
            BarTop     = (& $px 38)
            BarH       = (& $px 7)
            BarSeedW   = (& $px 7)
            DetailTop  = (& $px 54)
            DetailH    = (& $px 18)
            StampInset = (& $px 24)
            StampH     = (& $px 18)
            Radius     = (& $px 16)
            EdgeInset  = (& $px 22)
            TrendW     = (& $px 56)
            TrendH     = (& $px 20)
            TrendGap   = (& $px 8)
            TrendPad   = (& $px 6)
            FontName   = 9.5
            FontPct    = 14.5
            FontDualPct = 12.75
            FontDetail = 8.0
        }
    }

    $innerW = $metrics.ContentW - $metrics.CardPadX * 2
    $trendSpace = if ($ShowTrend) { $metrics.TrendW + $metrics.TrendGap } else { 0 }
    $metrics.InnerW = $innerW
    $metrics.BarTrackW = [Math]::Max((& $px 80), ($innerW - $trendSpace))
    $metrics.ShowTrend = [bool]$ShowTrend

    $columnCount = ConvertTo-WidgetLayoutColumns $Columns 1
    $metrics.Columns = $columnCount
    $metrics.ColumnStride = $metrics.ContentW + $metrics.ColumnGap
    $metrics.FormWidth = $metrics.MarginX * 2 + $columnCount * $metrics.ContentW + ($columnCount - 1) * $metrics.ColumnGap
    return $metrics
}

function Get-WidgetLayoutRowAnchor {
    param($Metrics, [int]$Index, [int[]]$RowHeights = @())
    if (-not $Metrics) { $Metrics = Get-WidgetLayoutMetrics }
    $columns = 1
    if ($Metrics['Columns']) { $columns = [Math]::Max(1, [int]$Metrics.Columns) }
    $gap = if ($Metrics['CardGap']) { [int]$Metrics.CardGap } else { 8 }
    $i = [Math]::Max(0, $Index)
    $column = $i % $columns
    $band = [int][Math]::Floor($i / [double]$columns)
    $offsetY = $band * ([int]$Metrics.RowH + $gap)
    if ($RowHeights.Count -gt 0) {
        $offsetY = 0
        for ($b = 0; $b -lt $band; $b++) {
            $height = 0
            for ($c = 0; $c -lt $columns; $c++) {
                $slot = $b * $columns + $c
                if ($slot -lt $RowHeights.Count) { $height = [Math]::Max($height, $RowHeights[$slot]) }
            }
            $offsetY += $height + $gap
        }
    }
    return @{
        Column = $column
        Band   = $band
        X      = [int]($Metrics.MarginX + $column * [int]$Metrics.ColumnStride)
        Y      = [int]($Metrics.TopPad + $offsetY)
    }
}

function Get-WidgetFormHeight {
    param($Metrics, [int]$RowCount, [int[]]$RowHeights = @())
    if (-not $Metrics) { $Metrics = Get-WidgetLayoutMetrics }
    $n = [Math]::Max(1, $RowCount)
    $columns = 1
    if ($Metrics['Columns']) { $columns = [Math]::Max(1, [int]$Metrics.Columns) }
    $gap = if ($Metrics['CardGap']) { [int]$Metrics.CardGap } else { 8 }
    $bands = [int][Math]::Ceiling($n / [double]$columns)
    $contentHeight = $bands * $Metrics.RowH + [Math]::Max(0, $bands - 1) * $gap
    if ($RowHeights.Count -gt 0) {
        $contentHeight = 0
        for ($b = 0; $b -lt $bands; $b++) {
            $height = 0
            for ($c = 0; $c -lt $columns; $c++) {
                $slot = $b * $columns + $c
                if ($slot -lt $RowHeights.Count) { $height = [Math]::Max($height, $RowHeights[$slot]) }
            }
            $contentHeight += $height
            if ($b -lt ($bands - 1)) { $contentHeight += $gap }
        }
    }
    return $Metrics.TopPad + $contentHeight + $Metrics.BottomPad
}

function Get-WidgetProviderRowHeight {
    param($Metrics, [string]$Kind)
    $compact = $Metrics.Layout -eq 'compact'
    $scale = [double]$Metrics.RowH / $(if ($compact) { 56.0 } else { 82.0 })
    if ($Kind -in @('codex', 'gemini')) { return [int][Math]::Round($(if ($compact) { 108.0 } else { 126.0 }) * $scale) }
    if ($Kind -in @('deepseek', 'workbuddy')) { return [int][Math]::Round($(if ($compact) { 56.0 } else { 70.0 }) * $scale) }
    return [int]$Metrics.RowH
}