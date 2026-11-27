# 古时辰 · 桌面圆盘时钟
# 悬浮在桌面的 24 小时时辰表盘：指针指时辰，外圈十二时辰

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

$Dir     = Join-Path $env:APPDATA 'GushiClock'
$Cfg     = Join-Path $Dir 'config.txt'
$RunKey  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$AppName = 'GushiClockWidget'

$NAMES  = @('子','丑','寅','卯','辰','巳','午','未','申','酉','戌','亥')
$ALIAS  = @('夜半','鸡鸣','平旦','日出','食时','隅中','日中','日昳','晡时','日入','黄昏','人定')
$STARTS = @(23,1,3,5,7,9,11,13,15,17,19,21)
$CN     = @('零','一','二','三','四','五','六','七','八','九','十')
$MONTHS = @('正月','二月','三月','四月','五月','六月','七月','八月','九月','十月','冬月','腊月')
$WEEKS  = @('星期日','星期一','星期二','星期三','星期四','星期五','星期六')
$GAN    = '甲乙丙丁戊己庚辛壬癸'
$ZHI    = '子丑寅卯辰巳午未申酉戌亥'

$C = 106.0          # 圆心
$SIZE = 212         # 盘面直径
$script:uiScale = 1.0
$script:dateCacheDate = [DateTime]::MinValue
$script:lastIdx = -1

$xaml = @'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
            xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
            HorizontalAlignment="Center">
  <TextBlock x:Name="dateLine" FontFamily="Microsoft YaHei" FontSize="9.5"
             Foreground="#A8C9A227" TextAlignment="Center" HorizontalAlignment="Center"
             Margin="0,0,0,6" Text="农历" />
  <Canvas x:Name="dial" Width="212" Height="212" />
  <TextBlock x:Name="clockText" FontFamily="KaiTi, Microsoft YaHei" FontSize="14"
             Foreground="#E6F2E9D2" TextAlignment="Center" HorizontalAlignment="Center"
             Margin="0,6,0,0" Text="子时 · 00:00:00" />
  <TextBlock x:Name="metaText" FontFamily="Microsoft YaHei" FontSize="10.5"
             Foreground="#B8C9A227" TextAlignment="Center" HorizontalAlignment="Center"
             Margin="0,4,0,0" Text="第一刻 · 日间不计" />
</StackPanel>
'@

$root = [System.Windows.Markup.XamlReader]::Parse($xaml)
$dateLine  = $root.FindName('dateLine')
$dial      = $root.FindName('dial')
$clockText = $root.FindName('clockText')
$metaText  = $root.FindName('metaText')

# ---------------- 配色 ----------------
$faceBrush  = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(168, 10, 13, 18))
$edgeBrush  = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(105, 201, 162, 39))
$goldSolid  = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(235, 226, 188, 116))
$goldFaint  = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(80, 201, 162, 39))
$tickBrush  = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(120, 201, 162, 39))
$minBrush   = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(190, 201, 162, 39))
$secBrush   = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(200, 236, 228, 203))
$textDim    = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(58, 236, 228, 203))
$textLit    = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(205, 242, 224, 170))

# ---------------- 表盘 ----------------
$face = [System.Windows.Shapes.Ellipse]::new()
$face.Width = $SIZE
$face.Height = $SIZE
$face.Fill = $faceBrush
$face.Stroke = $edgeBrush
$face.StrokeThickness = 1.2
[System.Windows.Controls.Canvas]::SetLeft($face, 0)
[System.Windows.Controls.Canvas]::SetTop($face, 0)
$dial.Children.Add($face) | Out-Null

# 内环
$ring2 = [System.Windows.Shapes.Ellipse]::new()
$ring2.Width = 192
$ring2.Height = 192
$ring2.Stroke = $goldFaint
$ring2.StrokeThickness = 0.7
$ring2.Fill = [System.Windows.Media.Brushes]::Transparent
[System.Windows.Controls.Canvas]::SetLeft($ring2, 10)
[System.Windows.Controls.Canvas]::SetTop($ring2, 10)
$dial.Children.Add($ring2) | Out-Null

# 刻度圈（虚线）
$dashRing = [System.Windows.Shapes.Ellipse]::new()
$dashRing.Width = 148
$dashRing.Height = 148
$dashRing.Stroke = $goldFaint
$dashRing.StrokeThickness = 0.8
$dashRing.Fill = [System.Windows.Media.Brushes]::Transparent
$dash = [System.Windows.Media.DoubleCollection]::new()
$dash.Add(2)
$dash.Add(3)
$dashRing.StrokeDashArray = $dash
[System.Windows.Controls.Canvas]::SetLeft($dashRing, 32)
[System.Windows.Controls.Canvas]::SetTop($dashRing, 32)
$dial.Children.Add($dashRing) | Out-Null

# 十二时辰刻度：小点 + 字
$labelNodes = @()
$tickNodes = @()
for ($i = 0; $i -lt 12; $i++) {
    $ang = (-90 + $i * 30) * [Math]::PI / 180
    $tx = $C + 84 * [Math]::Cos($ang)
    $ty = $C + 84 * [Math]::Sin($ang)
    $dot = [System.Windows.Shapes.Ellipse]::new()
    $dot.Width = 3
    $dot.Height = 3
    $dot.Fill = $tickBrush
    [System.Windows.Controls.Canvas]::SetLeft($dot, $tx - 1.5)
    [System.Windows.Controls.Canvas]::SetTop($dot, $ty - 1.5)
    $dial.Children.Add($dot) | Out-Null
    $tickNodes += $dot

    $tb = [System.Windows.Controls.TextBlock]::new()
    $tb.Text = $NAMES[$i]
    $tb.FontFamily = [System.Windows.Media.FontFamily]::new('KaiTi, Microsoft YaHei')
    $tb.FontSize = 15
    $tb.Width = 24
    $tb.Height = 24
    $tb.TextAlignment = [System.Windows.TextAlignment]::Center
    $tb.Foreground = $textDim
    $lx = $C + 63 * [Math]::Cos($ang)
    $ly = $C + 63 * [Math]::Sin($ang)
    [System.Windows.Controls.Canvas]::SetLeft($tb, $lx - 12)
    [System.Windows.Controls.Canvas]::SetTop($tb, $ly - 12)
    $dial.Children.Add($tb) | Out-Null
    $labelNodes += $tb
}

# 时辰针（24 小时一圈，子时居顶）
$hourRt = [System.Windows.Media.RotateTransform]::new()
$hourRt.CenterX = $C
$hourRt.CenterY = $C
$hourLine = [System.Windows.Shapes.Line]::new()
$hourLine.X1 = $C
$hourLine.Y1 = $C + 12
$hourLine.X2 = $C
$hourLine.Y2 = $C - 52
$hourLine.Stroke = $goldSolid
$hourLine.StrokeThickness = 3.4
$hourLine.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
$hourLine.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
$hourLine.RenderTransform = $hourRt
$dial.Children.Add($hourLine) | Out-Null

# 分针（60 分钟一圈）
$minRt = [System.Windows.Media.RotateTransform]::new()
$minRt.CenterX = $C
$minRt.CenterY = $C
$minLine = [System.Windows.Shapes.Line]::new()
$minLine.X1 = $C
$minLine.Y1 = $C + 14
$minLine.X2 = $C
$minLine.Y2 = $C - 66
$minLine.Stroke = $minBrush
$minLine.StrokeThickness = 2.2
$minLine.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
$minLine.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
$minLine.RenderTransform = $minRt
$dial.Children.Add($minLine) | Out-Null

# 秒针（60 秒一圈）
$secRt = [System.Windows.Media.RotateTransform]::new()
$secRt.CenterX = $C
$secRt.CenterY = $C
$secLine = [System.Windows.Shapes.Line]::new()
$secLine.X1 = $C
$secLine.Y1 = $C + 16
$secLine.X2 = $C
$secLine.Y2 = $C - 70
$secLine.Stroke = $secBrush
$secLine.StrokeThickness = 1
$secLine.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
$secLine.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
$secLine.RenderTransform = $secRt
$dial.Children.Add($secLine) | Out-Null

# 中心
$hub = [System.Windows.Shapes.Ellipse]::new()
$hub.Width = 9
$hub.Height = 9
$hub.Fill = $goldSolid
[System.Windows.Controls.Canvas]::SetLeft($hub, $C - 4.5)
[System.Windows.Controls.Canvas]::SetTop($hub, $C - 4.5)
$dial.Children.Add($hub) | Out-Null

# ---------------- 窗口 ----------------
$win = [System.Windows.Window]::new()
$win.Title = '古时辰'
$win.WindowStyle = [System.Windows.WindowStyle]::None
$win.AllowsTransparency = $true
$win.Background = [System.Windows.Media.Brushes]::Transparent
$win.ShowInTaskbar = $false
$win.Topmost = $true
$win.ResizeMode = [System.Windows.ResizeMode]::NoResize
$win.SizeToContent = [System.Windows.SizeToContent]::WidthAndHeight
$win.ShowActivated = $false
$win.Content = $root

# ---------------- 工具函数 ----------------
function SaveCfg {
    try {
        if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
        $wa = [System.Windows.SystemParameters]::WorkArea
        $L = $win.Left
        $T = $win.Top
        if ([double]::IsNaN($L) -or $L -lt $wa.Left -or $L -gt $wa.Right - 50) { $L = $wa.Right - $win.ActualWidth - 20 }
        if ([double]::IsNaN($T) -or $T -lt $wa.Top  -or $T -gt $wa.Bottom - 50) { $T = $wa.Bottom - $win.ActualHeight - 20 }
        $line = '{0:F0},{1:F0},{2:F2}' -f $L, $T, $script:uiScale
        [System.IO.File]::WriteAllText($Cfg, $line)
    } catch { }
}

function LoadCfg {
    $l = [double]::NaN
    $t = [double]::NaN
    $s = 1.0
    try {
        if (Test-Path $Cfg) {
            $parts = ([System.IO.File]::ReadAllText($Cfg)).Split(',')
            if ($parts.Length -ge 2) {
                $l = [double]$parts[0]
                $t = [double]$parts[1]
            }
            if ($parts.Length -ge 3) { $s = [double]$parts[2] }
        }
    } catch { $l = [double]::NaN }

    if ([double]::IsNaN($s) -or $s -lt 0.7) { $s = 1.0 }
    if ($s -gt 1.8) { $s = 1.8 }
    $script:uiScale = $s
    $root.LayoutTransform = [System.Windows.Media.ScaleTransform]::new($s, $s)
    $win.UpdateLayout()

    $wa = [System.Windows.SystemParameters]::WorkArea

    if ([double]::IsNaN($l) -or [double]::IsNaN($t)) {
        $win.Left = $wa.Right - $win.ActualWidth - 20
        $win.Top  = $wa.Bottom - $win.ActualHeight - 20
        return
    }
    $win.Left = $l
    $win.Top  = $t
    if ($win.Left -lt $wa.Left - 40 -or $win.Left -gt $wa.Right - 60) { $win.Left = $wa.Right - $win.ActualWidth - 20 }
    if ($win.Top  -lt $wa.Top  - 40 -or $win.Top  -gt $wa.Bottom - 60) { $win.Top  = $wa.Bottom - $win.ActualHeight - 20 }
}

function ApplyScale([double]$s) {
    $script:uiScale = $s
    $root.LayoutTransform = [System.Windows.Media.ScaleTransform]::new($s, $s)
    SaveCfg
}

function LunarDayName([int]$n) {
    if ($n -ge 1 -and $n -le 10) { return '初' + $CN[$n] }
    if ($n -lt 20) { return '十' + $CN[$n - 10] }
    if ($n -eq 20) { return '二十' }
    if ($n -lt 30) { return '廿' + $CN[$n - 20] }
    return '三十'
}

function LunarText([datetime]$now) {
    try {
        $cal  = [System.Globalization.ChineseLunisolarCalendar]::new()
        $ly   = $cal.GetYear($now)
        $lm   = $cal.GetMonth($now)
        $ld   = $cal.GetDayOfMonth($now)
        $leap = $cal.GetLeapMonth($ly)
        $isLeap = ($leap -gt 0 -and $lm -eq $leap)
        $month = $lm
        if ($leap -gt 0 -and $lm -ge $leap) { $month = $lm - 1 }
        if ($month -lt 1)  { $month = 1 }
        if ($month -gt 12) { $month = 12 }
        $sex = $cal.GetSexagenaryYear($now)
        $gan = $GAN.Substring($cal.GetCelestialStem($sex) - 1, 1)
        $zhi = $ZHI.Substring($cal.GetTerrestrialBranch($sex) - 1, 1)
        $leapTxt = ''
        if ($isLeap) { $leapTxt = '闰' }
        return $gan + $zhi + '年' + $leapTxt + $MONTHS[$month - 1] + (LunarDayName $ld)
    } catch { return '' }
}

function Update {
    try {
        $now = [DateTime]::Now
        $h   = $now.Hour
        $mi  = $now.Minute
        $se  = $now.Second

        $idx   = [int][Math]::Floor((($h + 1) % 24) / 2)
        $start = $STARTS[$idx]

        # 指针：时辰针 24 小时一圈，子时居顶
        $hourRt.Angle = (($h + $mi / 60.0 + $se / 3600.0) % 24.0) * 15.0
        $minRt.Angle  = $mi * 6.0 + $se * 0.1
        $secRt.Angle  = $se * 6.0

        $t       = $h * 60.0 + $mi + $se / 60.0
        $elapsed = ($t - $start * 60 + 1440) % 1440
        if ($elapsed -gt 120) { $elapsed = 120 }

        $clockText.Text = $NAMES[$idx] + '时 · ' + ('{0:00}:{1:00}:{2:00}' -f $h, $mi, $se)

        $ke = [int][Math]::Floor($elapsed / 15) + 1
        if ($ke -gt 8) { $ke = 8 }

        $off = ($t - 19 * 60 + 1440) % 1440
        if ($off -lt 600) {
            $g  = [int][Math]::Floor($off / 120) + 1
            $d  = [int][Math]::Floor(($off % 120) / 24) + 1
            $gd = $CN[$g] + '更' + $CN[$d] + '点'
        } else {
            $gd = '日间不计'
        }
        $metaText.Text = $ALIAS[$idx] + ' · 第' + $CN[$ke] + '刻 · ' + $gd

        # 高亮当前时辰
        if ($script:lastIdx -ne $idx) {
            for ($k = 0; $k -lt 12; $k++) {
                $a = (-90 + $k * 30) * [Math]::PI / 180
                if ($k -eq $idx) {
                    $labelNodes[$k].Foreground = $textLit
                    $labelNodes[$k].FontWeight = [System.Windows.FontWeights]::Bold
                    $tickNodes[$k].Width = 5
                    $tickNodes[$k].Height = 5
                    [System.Windows.Controls.Canvas]::SetLeft($tickNodes[$k], $C + 84 * [Math]::Cos($a) - 2.5)
                    [System.Windows.Controls.Canvas]::SetTop($tickNodes[$k], $C + 84 * [Math]::Sin($a) - 2.5)
                } else {
                    $labelNodes[$k].Foreground = $textDim
                    $labelNodes[$k].FontWeight = [System.Windows.FontWeights]::Normal
                    $tickNodes[$k].Width = 3
                    $tickNodes[$k].Height = 3
                    [System.Windows.Controls.Canvas]::SetLeft($tickNodes[$k], $C + 84 * [Math]::Cos($a) - 1.5)
                    [System.Windows.Controls.Canvas]::SetTop($tickNodes[$k], $C + 84 * [Math]::Sin($a) - 1.5)
                }
            }
            $script:lastIdx = $idx
        }

        if ($script:dateCacheDate -ne $now.Date) {
            $script:dateCacheDate = $now.Date
            $dateLine.Text = (LunarText $now) + ' · ' + $WEEKS[[int]$now.DayOfWeek]
        }
    } catch { }
}

function IsAutoStart {
    try {
        Get-ItemProperty -Path $RunKey -Name $AppName -ErrorAction Stop | Out-Null
        return $true
    } catch { return $false }
}

function SetAutoStart([bool]$on) {
    try {
        if ($on) {
            $cmd = 'wscript.exe "' + (Join-Path $PSScriptRoot '启动古时辰.vbs') + '"'
            New-ItemProperty -Path $RunKey -Name $AppName -Value $cmd -PropertyType String -Force | Out-Null
        } else {
            Remove-ItemProperty -Path $RunKey -Name $AppName -ErrorAction SilentlyContinue
        }
    } catch { }
}

# ---------------- 右键菜单 ----------------
$menu = [System.Windows.Controls.ContextMenu]::new()
$menu.FontFamily = [System.Windows.Media.FontFamily]::new('Microsoft YaHei')
$menu.FontSize = 12

$topItem = [System.Windows.Controls.MenuItem]::new()
$topItem.Header = '置顶显示'
$topItem.IsCheckable = $true
$topItem.IsChecked = $true
$topItem.add_Click({ param($s, $e) $win.Topmost = $s.IsChecked })
$menu.Items.Add($topItem) | Out-Null

$bgItem = [System.Windows.Controls.MenuItem]::new()
$bgItem.Header = '透明盘面'
$bgItem.IsCheckable = $true
$bgItem.add_Click({
    param($s, $e)
    if ($s.IsChecked) {
        $face.Fill = [System.Windows.Media.Brushes]::Transparent
        $face.StrokeThickness = 0
    } else {
        $face.Fill = $faceBrush
        $face.StrokeThickness = 1.2
    }
})
$menu.Items.Add($bgItem) | Out-Null

$sizeItem = [System.Windows.Controls.MenuItem]::new()
$sizeItem.Header = '大小'
$sizeNames = @('小', '中', '大')
$sizeVals  = @(0.75, 1.0, 1.3)
for ($i = 0; $i -lt 3; $i++) {
    $sub = [System.Windows.Controls.MenuItem]::new()
    $sub.Header = $sizeNames[$i]
    $sub.Tag = $sizeVals[$i]
    $sub.add_Click({ param($s, $e) ApplyScale ([double]$s.Tag) })
    $sizeItem.Items.Add($sub) | Out-Null
}
$menu.Items.Add($sizeItem) | Out-Null

$autoItem = [System.Windows.Controls.MenuItem]::new()
$autoItem.Header = '开机自启'
$autoItem.IsCheckable = $true
$autoItem.IsChecked = IsAutoStart
$autoItem.add_Click({ param($s, $e) SetAutoStart($s.IsChecked) })
$menu.Items.Add($autoItem) | Out-Null

$menu.Items.Add([System.Windows.Controls.Separator]::new()) | Out-Null

$exitItem = [System.Windows.Controls.MenuItem]::new()
$exitItem.Header = '退出'
$exitItem.add_Click({ param($s, $e) $win.Close() })
$menu.Items.Add($exitItem) | Out-Null

$win.ContextMenu = $menu

# ---------------- 事件 ----------------
$root.add_MouseLeftButtonDown({
    param($s, $e)
    if ($e.ChangedButton -eq [System.Windows.Input.MouseButton]::Left) {
        try { $win.DragMove() } catch { }
        SaveCfg
    }
})

$timer = [System.Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(500)
$timer.add_Tick({ Update })

$win.add_Loaded({
    $win.UpdateLayout()
    LoadCfg
    Update
    $timer.Start()
})

$win.add_Closing({
    SaveCfg
    $timer.Stop()
})

[void]$win.ShowDialog()
