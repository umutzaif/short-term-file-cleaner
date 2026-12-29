# Kısa Süreli Dosya Temizleyici v3.5
# Ana uygulama: Genel Bakış, İnceleme (Sil / Koru / Atla), Korunanlar, Ayarlar, Geçmiş, Hakkında
# GitHub: https://github.com/umutzaif/short-term-file-cleaner
#
# Normalde kök klasördeki "Dosya Temizleyici.exe" ile açılır (PowerShell penceresi olmadan).
#   MainApp.ps1                 -> Genel Bakış (ilk açılışta kurulum sihirbazı)
#   MainApp.ps1 -Startup        -> Oturum açılışı: süresi dolanları siler, uygulamayı açar
#                                  (incelenecek dosya varsa İnceleme sayfasıyla)
#   MainApp.ps1 -Setup a,b,c    -> Kurulum seçimlerini uygular (autostart, desktop, foldericon)

param([switch]$Startup, [string]$Setup)

. (Join-Path $PSScriptRoot 'Core.ps1')

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# UI kitini derler; sonuç %LOCALAPPDATA% altında önbelleklenir, sonraki açılışlar anında olur.
function Import-UiKit {
    $source = Get-Content -LiteralPath (Join-Path $script:SystemFolder 'UiKit.cs') -Raw -Encoding UTF8
    $sha = [System.Security.Cryptography.SHA1]::Create()
    $hash = -join ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($source))[0..5] | ForEach-Object { $_.ToString('x2') })
    $cacheDir = Join-Path $env:LOCALAPPDATA 'ShortTermFileCleaner'
    $dll = Join-Path $cacheDir "UiKit-$hash.dll"
    try {
        if (-not (Test-Path -LiteralPath $dll)) {
            New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
            Get-ChildItem -LiteralPath $cacheDir -Filter 'UiKit-*.dll' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            Add-Type -TypeDefinition $source -ReferencedAssemblies System.Windows.Forms, System.Drawing -OutputAssembly $dll -OutputType Library -ErrorAction Stop
        }
        Add-Type -Path $dll -ErrorAction Stop
    }
    catch {
        if (-not ('StfcUi.Theme' -as [type])) {
            Add-Type -TypeDefinition $source -ReferencedAssemblies System.Windows.Forms, System.Drawing
        }
    }
}

Import-UiKit
[StfcUi.Native]::HideOwnConsole()
[StfcUi.Native]::EnableDpiAwareness()
[System.Windows.Forms.Application]::EnableVisualStyles()

#region Tek örnek
$createdNew = $false
$script:InstanceMutex = New-Object System.Threading.Mutex($true, 'Local\ShortTermFileCleaner.UI', [ref]$createdNew)
if (-not $createdNew) {
    [void][StfcUi.Native]::ActivateWindow($script:AppTitle)
    exit
}
#endregion

Invoke-Migration
if ($Setup) { $script:SetupErrors = Invoke-Setup -Options ($Setup -split ',') -AllowElevation }

#region Oturum açılışı taraması
$script:AutoDeleted = 0
$script:StartupPending = 0
if ($Startup) {
    Invoke-LogRotation
    $cfg = Get-Config
    Write-Log "Baslangic taramasi: Uyari=$($cfg.warningDays) gun, Silme=$($cfg.deletionDays) gun"
    $script:AutoDeleted = Invoke-AutoCleanup -Config $cfg
    $script:StartupPending = @(Get-ManagedFiles -Config $cfg | Where-Object { $_.Stage -eq 'warning' }).Count
    if ($script:StartupPending -gt 0) { Write-Log "Uyari: $($script:StartupPending) dosya incelemeyi bekliyor" }
    $script:LostAtStartup = @(Get-LostEntries).Count
    if ($script:LostAtStartup -gt 0) { Write-Log "Uyari: $($script:LostAtStartup) korunan dosya yerinde yok" }
    if ($script:StartupPending -eq 0 -and $script:LostAtStartup -eq 0 -and -not $cfg.showOnStartup) {
        Sync-ProtectedCopies
        Write-Log 'Islem gerektiren dosya bulunamadi'
        exit
    }
}
#endregion

#region Tema ve yardımcılar
$script:ThemeSetting = (Get-Config).theme
$useDark = switch ($script:ThemeSetting) {
    'light' { $false }
    'system' { [StfcUi.Theme]::SystemPrefersDark() }
    default { $true }
}
if (-not $useDark) { [StfcUi.Theme]::ApplyLight() }
$screenDpi = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero).DpiX
[StfcUi.Theme]::Scale = $screenDpi / 96
$installedFonts = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }
if ($installedFonts -contains 'Segoe Fluent Icons') { [StfcUi.Theme]::IconFamily = 'Segoe Fluent Icons' }

$C = @{
    Bg = [StfcUi.Theme]::Bg; Side = [StfcUi.Theme]::Side; Card = [StfcUi.Theme]::Card; CardHi = [StfcUi.Theme]::CardHi
    Border = [StfcUi.Theme]::Border; Text = [StfcUi.Theme]::Text; Muted = [StfcUi.Theme]::Muted
    Accent = [StfcUi.Theme]::Accent; Accent2 = [StfcUi.Theme]::Accent2
    Success = [StfcUi.Theme]::Success; Warning = [StfcUi.Theme]::Warning; Danger = [StfcUi.Theme]::Danger
}

$G = @{}
@{
    Home = 0xE80F; Review = 0xE7BA; Shield = 0xEA18; Settings = 0xE713; History = 0xE81C; Info = 0xE946
    Delete = 0xE74D; Folder = 0xE838; Refresh = 0xE72C; Skip = 0xE893; Add = 0xE710; Check = 0xE73E
    Clock = 0xE823; Files = 0xE8B7; Broom = 0xE75C; Power = 0xE7E8; Link = 0xE71B; Open = 0xE8E5
    Warn = 0xE7BA; Fire = 0xE945; Recycle = 0xE74D; Calendar = 0xE787; Bug = 0xEBE8; Clear = 0xE894
    Download = 0xE896; Sync = 0xE895; Moon = 0xE708; Sun = 0xE706; Monitor = 0xE7F4; Drive = 0xEDA2; Restore = 0xE7A7
}.GetEnumerator() | ForEach-Object { $G[$_.Key] = [string][char]$_.Value }

function Get-HeroColor {
    param([int]$Stop)
    if ([StfcUi.Theme]::IsDark) {
        if ($Stop -eq 1) { return [StfcUi.Gfx]::Mix($C.Card, $C.Accent, 0.45) } else { return [StfcUi.Gfx]::Mix($C.Card, $C.Accent2, 0.30) }
    }
    if ($Stop -eq 1) { return [StfcUi.Gfx]::Mix($C.Accent, [System.Drawing.Color]::Black, 0.08) } else { return [StfcUi.Gfx]::Mix($C.Accent2, $C.Accent, 0.35) }
}

function New-UiFont {
    param([float]$Size, [string]$Family = 'Segoe UI', [string]$Style = 'Regular')
    New-Object System.Drawing.Font($Family, $Size, [System.Drawing.FontStyle]$Style)
}

function Add-Dock {
    param($Parent, $Control, [string]$Dock = 'Top')
    $Control.Dock = $Dock
    $Parent.Controls.Add($Control)
    $Control.BringToFront()
}

function Add-Spacer {
    param($Parent, [int]$Height = 16, [string]$Dock = 'Top')
    $p = New-Object System.Windows.Forms.Panel
    $p.Height = $Height
    $p.Width = $Height
    Add-Dock $Parent $p $Dock
}

function New-Label {
    param([string]$Text, $Font, $Color = $C.Text, [string]$Align = 'MiddleLeft')
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $Text
    $l.Font = $Font
    $l.ForeColor = $Color
    $l.BackColor = [System.Drawing.Color]::Transparent
    $l.TextAlign = $Align
    $l.AutoEllipsis = $true
    $l
}

function New-Button {
    param([string]$Text, [string]$Glyph = '', [string]$Kind = 'Solid', $Accent = $C.Accent, [int]$Width = 150, [int]$Height = 40, [scriptblock]$OnClick)
    $b = New-Object StfcUi.ModernButton
    $b.Text = $Text
    $b.Glyph = $Glyph
    $b.Kind = $Kind
    $b.Accent = $Accent
    $b.Size = New-Object System.Drawing.Size($Width, $Height)
    $b.Margin = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
    if ($OnClick) { $b.Add_Click($OnClick) }
    $b
}

function New-Card {
    param([int]$Height = 100, [int]$Pad = 20)
    $card = New-Object StfcUi.Card
    $card.Height = $Height
    $card.Padding = New-Object System.Windows.Forms.Padding($Pad)
    $card
}

function New-Grid {
    $grid = New-Object StfcUi.DarkGrid
    $grid.ScrollBars = 'Vertical'
    $grid
}

function Format-Size {
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return '{0:N1} GB' -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return '{0:N1} MB' -f ($Bytes / 1MB) }
    if ($Bytes -ge 1KB) { return '{0:N0} KB' -f ($Bytes / 1KB) }
    return "$([int]$Bytes) B"
}

function Format-Age {
    param([double]$Days)
    if ($Days -lt 1) { return 'Bugün' }
    return '{0:N0} gün' -f [math]::Floor($Days)
}

function Get-LeftInfo {
    param($File)
    switch ($File.Stage) {
        'protected' { return @('Korunuyor', $C.Success) }
        'expired' { return @('Süresi doldu', $C.Danger) }
    }
    $d = [math]::Max(0, $File.DaysLeft)
    $text = if ($d -le 0) { 'Bugün' } elseif ($d -eq 1) { 'Yarın' } else { "$d gün" }
    $color = if ($File.Stage -eq 'fresh') { $C.Muted } elseif ($d -le 2) { $C.Danger } else { $C.Warning }
    return @($text, $color)
}

function Open-InExplorer {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) { Start-Process explorer.exe -ArgumentList "/select,`"$Path`"" }
}
#endregion

#region Ana pencere
$form = New-Object System.Windows.Forms.Form
$form.Text = $script:AppTitle
$form.AutoScaleMode = 'None'
$form.ClientSize = New-Object System.Drawing.Size(1180, 740)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $C.Bg
$form.ForeColor = $C.Text
$form.Font = New-UiFont 9.5
$form.Icon = if (Test-Path -LiteralPath $script:AppIcon) { New-Object System.Drawing.Icon($script:AppIcon) } else { [StfcUi.Gfx]::GlyphIcon($G.Clock, $C.Accent, $C.Accent2) }
$form.Add_HandleCreated({ [StfcUi.Native]::StyleWindow($form.Handle, $C.Side) })

# Kenar çubuğu
$side = New-Object System.Windows.Forms.Panel
$side.Width = 240
$side.BackColor = $C.Side
$side.Padding = New-Object System.Windows.Forms.Padding(14, 20, 14, 18)
Add-Dock $form $side 'Left'

$divider = New-Object System.Windows.Forms.Panel
$divider.Width = 1
$divider.BackColor = $C.Border
Add-Dock $form $divider 'Left'

$content = New-Object System.Windows.Forms.Panel
$content.BackColor = $C.Bg
$content.Padding = New-Object System.Windows.Forms.Padding(36, 28, 36, 26)
Add-Dock $form $content 'Fill'

# Marka alanı
$brand = New-Object System.Windows.Forms.Panel
$brand.Height = 64
Add-Dock $side $brand 'Top'

function Get-AppImage {
    if (-not (Test-Path -LiteralPath $script:AppPng)) { return $null }
    $ms = New-Object System.IO.MemoryStream(, [System.IO.File]::ReadAllBytes($script:AppPng))
    [System.Drawing.Image]::FromStream($ms)
}
$logo = New-Object System.Windows.Forms.PictureBox
$logo.SetBounds(2, 4, 50, 50)
$logo.SizeMode = 'Zoom'
$logo.BackColor = [System.Drawing.Color]::Transparent
$logo.Image = Get-AppImage
$brand.Controls.Add($logo)

$brandTitle = New-Label 'Kısa Süreli' (New-UiFont 11.5 'Segoe UI Semibold')
$brandTitle.SetBounds(60, 6, 160, 24)
$brand.Controls.Add($brandTitle)
$brandSub = New-Label 'Dosya Temizleyici' (New-UiFont 9) $C.Muted
$brandSub.SetBounds(60, 29, 160, 20)
$brand.Controls.Add($brandSub)

Add-Spacer $side 18
$navCaption = New-Label 'MENÜ' (New-UiFont 8 'Segoe UI Semibold') $C.Muted
$navCaption.Height = 26
$navCaption.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
Add-Dock $side $navCaption 'Top'

$script:Pages = [ordered]@{}
$script:NavItems = @{}
$navDefs = @(
    @('dash', 'Genel Bakış', $G.Home),
    @('review', 'İnceleme', $G.Review),
    @('protected', 'Korunanlar', $G.Shield),
    @('folders', 'Klasörler', $G.Folder),
    @('settings', 'Ayarlar', $G.Settings),
    @('log', 'Geçmiş', $G.History),
    @('about', 'Hakkında', $G.Info)
)
foreach ($def in $navDefs) {
    $nav = New-Object StfcUi.NavItem
    $nav.Tag = $def[0]
    $nav.Text = $def[1]
    $nav.Glyph = $def[2]
    $nav.Height = 44
    $nav.Add_Click({ Show-Page $this.Tag })
    Add-Dock $side $nav 'Top'
    Add-Spacer $side 4
    $script:NavItems[$def[0]] = $nav
}

# Kenar çubuğu alt kısmı: otomatik başlatma durumu
$sideStatus = New-Card 74 14
$sideStatus.Fill = [StfcUi.Gfx]::Mix($C.Side, [StfcUi.Theme]::Overlay, 0.03)
$sideStatus.Radius = 12
Add-Dock $side $sideStatus 'Bottom'
$sideVersion = New-Label "v$script:AppVersion" (New-UiFont 8.5) $C.Muted 'MiddleCenter'
$sideVersion.Height = 30
Add-Dock $side $sideVersion 'Bottom'
$sideVersion.SendToBack()

$sideDot = New-Label '●' (New-UiFont 10) $C.Muted 'MiddleCenter'
$sideDot.SetBounds(10, 12, 20, 22)
$sideStatus.Controls.Add($sideDot)
$sideStatusTitle = New-Label 'Otomatik başlatma' (New-UiFont 9 'Segoe UI Semibold')
$sideStatusTitle.SetBounds(32, 10, 160, 22)
$sideStatus.Controls.Add($sideStatusTitle)
$sideStatusText = New-Label 'Kontrol ediliyor…' (New-UiFont 8.5) $C.Muted
$sideStatusText.SetBounds(32, 32, 170, 20)
$sideStatus.Controls.Add($sideStatusText)

# Bildirim (toast)
$toast = New-Card 46 0
$toast.Fill = $C.CardHi
$toast.Radius = 12
$toast.Visible = $false
$toastGlyph = New-Label '' (New-UiFont 11 ([StfcUi.Theme]::IconFamily)) $C.Success 'MiddleCenter'
$toastGlyph.SetBounds(10, 0, 30, 46)
$toast.Controls.Add($toastGlyph)
$toastText = New-Label '' (New-UiFont 9.75 'Segoe UI Semibold') $C.Text
$toastText.SetBounds(42, 0, 400, 46)
$toast.Controls.Add($toastText)
$content.Controls.Add($toast)
$toastTimer = New-Object System.Windows.Forms.Timer
$toastTimer.Interval = 3200
$toastTimer.Add_Tick({ $toastTimer.Stop(); $toast.Visible = $false })

function Show-Toast {
    param([string]$Message, $Color = $C.Success, [string]$Glyph = $G.Check)
    $toastText.Text = $Message
    $toastGlyph.Text = $Glyph
    $toastGlyph.ForeColor = $Color
    $toast.BorderColor = [StfcUi.Gfx]::Mix($C.CardHi, $Color, 0.5)
    $w = [System.Windows.Forms.TextRenderer]::MeasureText($Message, $toastText.Font).Width
    $toastText.Width = $w + 10
    $toast.Width = $w + 70
    $toast.Height = $toastText.Height
    $toast.Left = [int](($content.ClientSize.Width - $toast.Width) / 2)
    $toast.Top = $content.ClientSize.Height - $toast.Height - [StfcUi.Theme]::S(104)
    $toast.Visible = $true
    $toast.BringToFront()
    $toastTimer.Stop()
    $toastTimer.Start()
}

# Korunan bir dosya başka yoldan silindiğinde tüm sayfaların üstünde görünen bildirim: Kurtar / Sil
$alertHost = New-Object System.Windows.Forms.Panel
$alertHost.Height = 84
$alertHost.Visible = $false
$alertHost.Padding = New-Object System.Windows.Forms.Padding(0, 0, 0, 16)
Add-Dock $content $alertHost 'Top'
$alertCard = New-Card 68 13
$alertCard.Fill = [StfcUi.Gfx]::Mix($C.Card, $C.Danger, 0.12)
$alertCard.BorderColor = [StfcUi.Gfx]::Mix($C.Border, $C.Danger, 0.5)
Add-Dock $alertHost $alertCard 'Fill'
$alertButtons = New-Object System.Windows.Forms.FlowLayoutPanel
$alertButtons.FlowDirection = 'RightToLeft'
$alertButtons.WrapContents = $false
$alertButtons.AutoSize = $true
$alertButtons.AutoSizeMode = 'GrowAndShrink'
Add-Dock $alertCard $alertButtons 'Right'
$btnRestore = New-Button 'Kurtar' $G.Restore 'Solid' $C.Success 116 40 { Invoke-RestoreFlow @($script:Lost | Select-Object -First 1) }
$btnForget = New-Button 'Sil' $G.Delete 'Outline' $C.Danger 90 40 { Invoke-ForgetFlow }
$btnRestoreAll = New-Button 'Tümünü kurtar' '' 'Ghost' $C.Accent 130 40 { Invoke-RestoreFlow $script:Lost }
foreach ($b in @($btnForget, $btnRestore, $btnRestoreAll)) { $alertButtons.Controls.Add($b) }
$alertGlyph = New-Label $G.Warn (New-UiFont 15 ([StfcUi.Theme]::IconFamily)) $C.Danger 'MiddleCenter'
$alertGlyph.Width = 40
Add-Dock $alertCard $alertGlyph 'Left'
$alertTexts = New-Object System.Windows.Forms.Panel
$alertTexts.BackColor = [System.Drawing.Color]::Transparent
$alertTexts.Padding = New-Object System.Windows.Forms.Padding(6, 0, 0, 0)
Add-Dock $alertCard $alertTexts 'Fill'
$alertTitle = New-Label '' (New-UiFont 10 'Segoe UI Semibold')
$alertTitle.Height = 22
Add-Dock $alertTexts $alertTitle 'Top'
$alertSub = New-Label '' (New-UiFont 9) $C.Muted 'TopLeft'
Add-Dock $alertTexts $alertSub 'Fill'

# Şerit yalnızca karar verilen sayfalarda görünür (Ayarlar gibi dolu sayfaları aşağı itmesin);
# diğer sayfalarda menüdeki rozet uyarır. Pencere alçaksa Genel Bakış'ın orta satırı yer açar.
$script:Lost = @()
function Update-AlertLayout {
    $show = $script:Lost.Count -gt 0 -and @('dash', 'review', 'protected') -contains $script:CurrentPage
    $alertHost.Visible = $show
    $lifeRow.Visible = -not ($show -and $content.ClientSize.Height -lt [StfcUi.Theme]::S(720))
}

function New-Page {
    param([string]$Name, [string]$Title, [string]$Subtitle)
    $page = New-Object System.Windows.Forms.Panel
    $page.Visible = $false
    Add-Dock $content $page 'Fill'

    $header = New-Object System.Windows.Forms.Panel
    $header.Height = 66
    Add-Dock $page $header 'Top'

    $actions = New-Object System.Windows.Forms.FlowLayoutPanel
    $actions.FlowDirection = 'RightToLeft'
    $actions.WrapContents = $false
    $actions.AutoSize = $true
    $actions.AutoSizeMode = 'GrowAndShrink'
    $actions.Padding = New-Object System.Windows.Forms.Padding(0, 10, 0, 0)
    Add-Dock $header $actions 'Right'

    $titles = New-Object System.Windows.Forms.Panel
    Add-Dock $header $titles 'Fill'
    $lblTitle = New-Label $Title (New-UiFont 20 'Segoe UI Semibold')
    $lblTitle.Height = 38
    $lblTitle.TextAlign = 'BottomLeft'
    Add-Dock $titles $lblTitle 'Top'
    $lblSub = New-Label $Subtitle (New-UiFont 10) $C.Muted 'TopLeft'
    $lblSub.Height = 26
    Add-Dock $titles $lblSub 'Top'

    Add-Spacer $page 20
    $script:Pages[$Name] = $page
    @{ Page = $page; Actions = $actions; Subtitle = $lblSub; Title = $lblTitle }
}

function Show-Page {
    param([string]$Name)
    foreach ($key in @($script:Pages.Keys)) {
        $script:Pages[$key].Visible = ($key -eq $Name)
        $script:NavItems[$key].Active = ($key -eq $Name)
    }
    $script:CurrentPage = $Name
    Update-AlertLayout
    if ($Name -eq 'log') { Update-LogView }
}
#endregion

#region Sayfa: Genel Bakış
$dash = New-Page 'dash' 'Genel Bakış' 'short-term-files klasörünün anlık durumu'
$dash.Actions.Controls.Add((New-Button 'Şimdi Temizle' $G.Broom 'Solid' $C.Accent 160 40 {
            $cfg = Get-Config
            Write-Log 'Manuel temizlik baslatildi'
            $n = Invoke-AutoCleanup -Config $cfg
            Update-All
            $warn = @($script:Files | Where-Object { $_.Stage -eq 'warning' }).Count
            if ($warn -gt 0) {
                Show-Page 'review'
                Show-Toast "$n dosyanın süresi dolmuştu ve silindi · $warn dosya incelemenizi bekliyor" $C.Warning $G.Review
            }
            else { Show-Toast "Temizlik tamamlandı · $n dosya silindi" }
        }))
$dash.Actions.Controls.Add((New-Button 'Klasörü Aç' $G.Folder 'Ghost' $C.Accent 140 40 {
            Start-Process explorer.exe -ArgumentList "`"$script:BaseFolder`""
        }))
$btnDashUpdate = New-Button 'Güncelle' $G.Download 'Solid' $C.Success 190 40 { Start-UpdateInstall }
$btnDashUpdate.Visible = $false
$dash.Actions.Controls.Add($btnDashUpdate)

$tiles = New-Object System.Windows.Forms.TableLayoutPanel
$tiles.Height = 134
$tiles.ColumnCount = 4
$tiles.RowCount = 1
for ($i = 0; $i -lt 4; $i++) { [void]$tiles.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 25))) }
[void]$tiles.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
Add-Dock $dash.Page $tiles 'Top'

function New-Tile {
    param([string]$Title, [string]$Glyph, $Accent, [int]$Col)
    $t = New-Object StfcUi.StatTile
    $t.Title = $Title
    $t.Glyph = $Glyph
    $t.Accent = $Accent
    $t.Dock = 'Fill'
    $right = if ($Col -lt 3) { 16 } else { 0 }
    $t.Margin = New-Object System.Windows.Forms.Padding(0, 0, $right, 0)
    $tiles.Controls.Add($t, $Col, 0)
    $t
}
$tileTotal = New-Tile 'Toplam dosya' $G.Files $C.Accent 0
$tileWarn = New-Tile 'İnceleme bekliyor' $G.Review $C.Warning 1
$tileSoon = New-Tile 'Yakında silinecek' $G.Clock $C.Danger 2
$tileProt = New-Tile 'Korunan' $G.Shield $C.Success 3

Add-Spacer $dash.Page 18
# Yaşam döngüsü (sol) + kazanılan alan (sağ)
$lifeRow = New-Object System.Windows.Forms.TableLayoutPanel
$lifeRow.Height = 140
$lifeRow.ColumnCount = 2
$lifeRow.RowCount = 1
[void]$lifeRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 62)))
[void]$lifeRow.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 38)))
[void]$lifeRow.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
Add-Dock $dash.Page $lifeRow 'Top'
$lifeCard = New-Card 140 22
$lifeCard.Dock = 'Fill'
$lifeCard.Margin = New-Object System.Windows.Forms.Padding(0, 0, 16, 0)
$lifeRow.Controls.Add($lifeCard, 0, 0)
$tileSaved = New-Object StfcUi.StatTile
$tileSaved.Title = 'Kazanılan alan'
$tileSaved.Glyph = $G.Drive
$tileSaved.Accent = $C.Success
$tileSaved.Dock = 'Fill'
$tileSaved.Margin = New-Object System.Windows.Forms.Padding(0)
$lifeRow.Controls.Add($tileSaved, 1, 0)
$lifeTitle = New-Label 'Dosya yaşam döngüsü' (New-UiFont 11 'Segoe UI Semibold')
$lifeTitle.Height = 28
Add-Dock $lifeCard $lifeTitle 'Top'
Add-Spacer $lifeCard 12
$lifeBar = New-Object StfcUi.LifecycleBar
Add-Dock $lifeCard $lifeBar 'Fill'

Add-Spacer $dash.Page 18
$dashBottom = New-Object System.Windows.Forms.TableLayoutPanel
$dashBottom.ColumnCount = 2
$dashBottom.RowCount = 1
[void]$dashBottom.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 62)))
[void]$dashBottom.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 38)))
[void]$dashBottom.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
Add-Dock $dash.Page $dashBottom 'Fill'

# Yaklaşan silmeler
$upCard = New-Card 100 18
$upCard.Dock = 'Fill'
$upCard.Margin = New-Object System.Windows.Forms.Padding(0, 0, 16, 0)
$dashBottom.Controls.Add($upCard, 0, 0)
$upHeader = New-Object System.Windows.Forms.Panel
$upHeader.Height = 40
Add-Dock $upCard $upHeader 'Top'
$upAll = New-Button 'Tümünü incele' $G.Skip 'Soft' $C.Accent 150 34 { Show-Page 'review' }
Add-Dock $upHeader $upAll 'Right'
$upTitle = New-Label 'Yaklaşan otomatik silmeler' (New-UiFont 11 'Segoe UI Semibold')
Add-Dock $upHeader $upTitle 'Fill'
Add-Spacer $upCard 6
$upGrid = New-Grid
[void]$upGrid.AddText('ext', 'TÜR', 64, $false)
[void]$upGrid.AddText('name', 'DOSYA', 0, $true)
[void]$upGrid.AddText('left', 'KALAN', 96, $false)
$upGrid.Add_CellDoubleClick({ param($s, $e) if ($e.RowIndex -ge 0) { Open-InExplorer ([string]$upGrid.Rows[$e.RowIndex].Tag) } })
Add-Dock $upCard $upGrid 'Fill'
$upEmpty = New-Label 'Önümüzdeki günlerde silinecek dosya yok.' (New-UiFont 10) $C.Muted 'MiddleCenter'
$upEmpty.Visible = $false
Add-Dock $upCard $upEmpty 'Fill'

# Otomatik başlatma kartı
$autoCard = New-Card 100 22
$autoCard.Dock = 'Fill'
$autoCard.Margin = New-Object System.Windows.Forms.Padding(0)
$dashBottom.Controls.Add($autoCard, 1, 0)
$autoTitle = New-Label 'Otomatik başlatma' (New-UiFont 11 'Segoe UI Semibold')
$autoTitle.Height = 30
Add-Dock $autoCard $autoTitle 'Top'
$autoState = New-Label 'Kontrol ediliyor…' (New-UiFont 18 'Segoe UI Semibold') $C.Muted
$autoState.Height = 44
Add-Dock $autoCard $autoState 'Top'
$autoDesc = New-Label '' (New-UiFont 9.5) $C.Muted 'TopLeft'
$autoDesc.Height = 64
Add-Dock $autoCard $autoDesc 'Top'
$autoLast = New-Label '' (New-UiFont 9) $C.Muted 'TopLeft'
$autoLast.Height = 24
Add-Dock $autoCard $autoLast 'Top'
$autoBtn = New-Button 'Kur' $G.Power 'Solid' $C.Accent 200 42 {
    try {
        if ($script:TaskInfo -and $script:TaskInfo.IsCurrent) {
            $ans = [System.Windows.Forms.MessageBox]::Show('Otomatik başlatma kapatılsın mı? Oturum açılışında dosyalar artık denetlenmeyecek.', 'Onay', 'YesNo', 'Question')
            if ($ans -ne 'Yes') { return }
            [void](Uninstall-CleanupTask -AllowElevation)
            Show-Toast 'Otomatik başlatma kapatıldı' $C.Warning $G.Power
        }
        else {
            Install-CleanupTask -AllowElevation
            Show-Toast 'Otomatik başlatma etkin · oturum açılışında uygulama açılacak'
        }
    }
    catch { [System.Windows.Forms.MessageBox]::Show("İşlem başarısız: $($_.Exception.Message)", 'Hata', 'OK', 'Error') | Out-Null }
    Update-TaskStatus
}
Add-Dock $autoCard $autoBtn 'Bottom'
#endregion

#region Sayfa: İnceleme
$rev = New-Page 'review' 'İnceleme' ''
$script:ReviewMode = 'warning'

$revToolbar = New-Object System.Windows.Forms.FlowLayoutPanel
$revToolbar.Height = 38
$revToolbar.WrapContents = $false
Add-Dock $rev.Page $revToolbar 'Top'
$chipWarn = New-Button 'Uyarıdakiler' $G.Review 'Ghost' $C.Accent 150 36 { $script:ReviewMode = 'warning'; Update-ReviewGrid }
$chipAll = New-Button 'Tüm dosyalar' $G.Files 'Ghost' $C.Accent 150 36 { $script:ReviewMode = 'all'; Update-ReviewGrid }
foreach ($chip in @($chipWarn, $chipAll)) {
    $chip.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
    $revToolbar.Controls.Add($chip)
}
$revHint = New-Label 'Satıra tıklayarak seçin · çift tıklayarak klasörde gösterin' (New-UiFont 9) $C.Muted
$revHint.AutoSize = $false
$revHint.Size = New-Object System.Drawing.Size(420, 36)
$revHint.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
$revToolbar.Controls.Add($revHint)

Add-Spacer $rev.Page 14

# Alt eylem çubuğu
$revBar = New-Card 72 14
Add-Dock $rev.Page $revBar 'Bottom'
Add-Spacer $rev.Page 14 'Bottom'
$revButtons = New-Object System.Windows.Forms.FlowLayoutPanel
$revButtons.FlowDirection = 'RightToLeft'
$revButtons.WrapContents = $false
$revButtons.Width = 600
Add-Dock $revBar $revButtons 'Right'
$revSummary = New-Label '' (New-UiFont 10 'Segoe UI Semibold')
$revSummary.Padding = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
Add-Dock $revBar $revSummary 'Fill'

function Wait-Ui {
    param([int]$Milliseconds)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    do {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 8
    } while ($sw.ElapsedMilliseconds -lt $Milliseconds)
}

# Onay -> animasyonlu silme -> sonuç özeti. Her dosya gerçekten silindikçe ilerleme halkası dolar.
function Invoke-DeleteFlow {
    param([string[]]$Paths)
    $script:DelPaths = $Paths
    $script:DelConfig = Get-Config
    $script:DelResult = $null
    $size = [long]0
    foreach ($p in $Paths) { if ($script:FileIndex.ContainsKey($p)) { $size += $script:FileIndex[$p].Size } }

    $script:DelDialog = New-Object StfcUi.DeleteDialog
    $script:DelDialog.Icon = $form.Icon
    $script:DelDialog.Prepare([string[]]@($Paths | ForEach-Object { [System.IO.Path]::GetFileName($_) }), (Format-Size $size), $script:DelConfig.useRecycleBin)
    $script:DelDialog.Add_Confirmed({
            $script:DelPace = [math]::Max(25, [math]::Min(220, [int](1800 / [math]::Max(1, $script:DelPaths.Count))))
            Wait-Ui 250
            $r = Remove-Files -Paths $script:DelPaths -Recycle $script:DelConfig.useRecycleBin -OnProgress {
                param($Path, $Ok, $Err)
                $script:DelDialog.Advance([System.IO.Path]::GetFileName($Path), $Ok)
                Wait-Ui $script:DelPace
            }
            Wait-Ui 450
            $freed = Format-Size $r.Freed
            if ($r.Failed.Count -eq 0) {
                $title = 'Temizlik tamamlandı'
                $sub = "$($r.Deleted) dosya silindi · $freed yer açıldı · toplam $(Format-Size (Get-CleanupStats).TotalBytes)"
            }
            else {
                $title = 'Kısmen tamamlandı'
                $sub = "$($r.Deleted) dosya silindi · $($r.Failed.Count) dosya silinemedi"
            }
            $note = if ($r.Failed.Count -gt 0) { 'Silinemeyen dosyalar başka bir programda açık olabilir. Ayrıntılar Geçmiş sayfasında.' }
            elseif ($script:DelConfig.useRecycleBin) { "Dosyalar Geri Dönüşüm Kutusu'nda; istediğiniz zaman geri alabilirsiniz." }
            else { 'Dosyalar kalıcı olarak silindi. Her işlem Geçmiş sayfasına kaydedildi.' }
            $script:DelDialog.Finish($title, $sub, $note, [string[]]$r.Failed)
            $script:DelResult = $r
        })
    [void]$script:DelDialog.ShowDialog($form)
    $script:DelDialog.Dispose()
    if ($script:DelResult) { Update-All }
}

$btnDelete = New-Button 'Sil' $G.Delete 'Solid' $C.Danger 130 42 {
    $paths = Get-CheckedPaths $revGrid
    if ($paths.Count -eq 0) { Show-Toast 'Önce en az bir dosya seçin' $C.Warning $G.Warn; return }
    $locked = @($paths | Where-Object { $script:FileIndex.ContainsKey($_) -and $script:FileIndex[$_].Stage -eq 'protected' })
    if ($locked.Count -gt 0) { Show-Toast "Seçimde $($locked.Count) korunan dosya var · silmek için önce korumasını kaldırın" $C.Warning $G.Shield; return }
    Invoke-DeleteFlow $paths
}
$btnProtect = New-Button 'Koru' $G.Shield 'Solid' $C.Success 130 42 {
    $paths = Get-CheckedPaths $revGrid
    if ($paths.Count -eq 0) { Show-Toast 'Önce en az bir dosya seçin' $C.Warning $G.Warn; return }
    $n = Add-Protection $paths
    Update-All
    $script:GuardTimer.Interval = 300
    Show-Toast "$n dosya korumaya alındı" $C.Success $G.Shield
}
$btnSkip = New-Button 'Atla' $G.Skip 'Ghost' $C.Accent 120 42 {
    Write-Log 'Kullanici dosyalari atlamayi secti'
    if ($Startup) { $form.Close() } else { Show-Page 'dash' }
}
$btnSelectAll = New-Button 'Tümünü seç' $G.Check 'Ghost' $C.Accent 140 42 { $revGrid.SetAll(-not $revGrid.AllChecked()) }
foreach ($b in @($btnDelete, $btnProtect, $btnSkip, $btnSelectAll)) { $revButtons.Controls.Add($b) }
$revButtons.Padding = New-Object System.Windows.Forms.Padding(0, 1, 0, 0)

$revCard = New-Card 100 10
Add-Dock $rev.Page $revCard 'Fill'
$revGrid = New-Grid
[void]$revGrid.AddCheck()
[void]$revGrid.AddText('ext', 'TÜR', 64, $false)
[void]$revGrid.AddText('name', 'DOSYA', 0, $true)
[void]$revGrid.AddText('folder', 'KLASÖR', 190, $false)
[void]$revGrid.AddText('size', 'BOYUT', 96, $false)
[void]$revGrid.AddText('age', 'YAŞ', 86, $false)
[void]$revGrid.AddText('left', 'SİLİNMESİNE', 120, $false)
$revGrid.Columns['size'].DefaultCellStyle.Alignment = 'MiddleRight'
$revGrid.Columns['folder'].DefaultCellStyle.ForeColor = $C.Muted
$revGrid.Columns['age'].DefaultCellStyle.ForeColor = $C.Muted
$revGrid.Add_CellValueChanged({ Update-ReviewSummary })
$revGrid.Add_CellDoubleClick({ param($s, $e) if ($e.RowIndex -ge 0) { Open-InExplorer ([string]$revGrid.Rows[$e.RowIndex].Tag) } })
Add-Dock $revCard $revGrid 'Fill'

$revEmpty = New-Object System.Windows.Forms.Panel
$revEmpty.Visible = $false
Add-Dock $revCard $revEmpty 'Fill'
$revEmptyGlyph = New-Label $G.Check (New-UiFont 34 ([StfcUi.Theme]::IconFamily)) $C.Success 'BottomCenter'
$revEmptyGlyph.Height = 150
Add-Dock $revEmpty $revEmptyGlyph 'Top'
$revEmptyTitle = New-Label 'Her şey yolunda' (New-UiFont 15 'Segoe UI Semibold') $C.Text 'MiddleCenter'
$revEmptyTitle.Height = 44
Add-Dock $revEmpty $revEmptyTitle 'Top'
$revEmptyText = New-Label 'İncelenecek dosya kalmadı. Diğer sayfalara soldaki menüden ulaşabilirsiniz.' (New-UiFont 10) $C.Muted 'TopCenter'
$revEmptyText.Height = 30
Add-Dock $revEmpty $revEmptyText 'Top'

function Get-CheckedPaths {
    param($Grid)
    $list = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $Grid.Rows.Count; $i++) {
        if ($Grid.IsChecked($i)) { $list.Add([string]$Grid.Rows[$i].Tag) }
    }
    , $list.ToArray()
}

function Update-ReviewSummary {
    $paths = Get-CheckedPaths $revGrid
    $size = 0
    foreach ($p in $paths) { if ($script:FileIndex.ContainsKey($p)) { $size += $script:FileIndex[$p].Size } }
    if ($revGrid.Rows.Count -eq 0) { $revSummary.Text = '' }
    elseif ($paths.Count -eq 0) { $revSummary.Text = 'Seçili dosya yok'; $revSummary.ForeColor = $C.Muted }
    else { $revSummary.Text = "$($paths.Count) dosya seçili · $(Format-Size $size)"; $revSummary.ForeColor = $C.Text }
    $btnSelectAll.Text = if ($revGrid.AllChecked()) { 'Seçimi kaldır' } else { 'Tümünü seç' }
    foreach ($b in @($btnDelete, $btnProtect)) { $b.Enabled = ($paths.Count -gt 0) }
}

function Update-ReviewGrid {
    $chipWarn.Selected = ($script:ReviewMode -eq 'warning')
    $chipAll.Selected = ($script:ReviewMode -eq 'all')
    $files = if ($script:ReviewMode -eq 'all') { $script:Files } else { $script:Files | Where-Object { $_.Stage -eq 'warning' } }
    $files = @($files | Sort-Object @{ Expression = { if ($_.Stage -eq 'protected') { 1 } else { 0 } } }, DaysLeft, Name)
    $defaultCheck = ($script:ReviewMode -eq 'warning')

    $revGrid.SuspendLayout()
    $revGrid.Rows.Clear()
    foreach ($f in $files) {
        $left = Get-LeftInfo $f
        $folder = if ($f.Folder) { $f.Folder } else { '—' }
        $check = $defaultCheck -and $f.Stage -ne 'protected'
        $i = $revGrid.Rows.Add($check, $f.Extension, $f.Name, $folder, (Format-Size $f.Size), (Format-Age $f.AgeDays), $left[0])
        $row = $revGrid.Rows[$i]
        $row.Tag = $f.FullName
        $row.Cells['left'].Style.ForeColor = $left[1]
    }
    $revGrid.ResumeLayout()
    $revGrid.ClearSelection()

    $warnCount = @($script:Files | Where-Object { $_.Stage -eq 'warning' }).Count
    $chipWarn.Text = "Uyarıdakiler ($warnCount)"
    $chipAll.Text = "Tüm dosyalar ($($script:Files.Count))"
    $rev.Subtitle.Text = if ($warnCount -gt 0) {
        "$warnCount dosya $($script:Config.warningDays) günden eski. Silmek, korumak ya da atlamak için seçin."
    }
    else { 'İncelenecek dosya yok.' }

    $empty = ($files.Count -eq 0)
    $revEmpty.Visible = $empty
    $revGrid.Visible = -not $empty
    Update-ReviewSummary
}
#endregion

#region Sayfa: Korunanlar
$prot = New-Page 'protected' 'Korunanlar' 'Bu dosyalar otomatik silinmez ve birer kopyaları saklanır.'
$prot.Actions.Controls.Add((New-Button 'Dosya Ekle' $G.Add 'Solid' $C.Accent 140 40 {
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.InitialDirectory = $script:BaseFolder
            $dlg.Multiselect = $true
            $dlg.Title = 'Korunacak dosyaları seçin'
            if ($dlg.ShowDialog($form) -ne 'OK') { return }
            $inside = @($dlg.FileNames | Where-Object { (Test-InManagedFolder $_) -and -not (Test-SystemPath (Get-RelativePath $_)) })
            if ($inside.Count -lt $dlg.FileNames.Count) { Show-Toast 'Yalnızca takip edilen klasörlerdeki kendi dosyalarınız korunabilir' $C.Warning $G.Warn }
            if ($inside.Count -gt 0) {
                $n = Add-Protection $inside
                Update-All
                $script:GuardTimer.Interval = 300
                Show-Toast "$n dosya korumaya alındı" $C.Success $G.Shield
            }
        }))
$prot.Actions.Controls.Add((New-Button 'Korumayı Kaldır' $G.Clear 'Outline' $C.Danger 170 40 {
            $rels = Get-CheckedPaths $protGrid
            if ($rels.Count -eq 0) { Show-Toast 'Önce en az bir dosya seçin' $C.Warning $G.Warn; return }
            $n = Remove-Protection $rels
            Update-All
            if ($n -eq 0) { Show-Toast 'Dosya yerinde değil; saklanan kopyası son kopya olduğu için koruma sürüyor' $C.Warning $G.Warn }
            else { Show-Toast "$n dosyanın koruması kaldırıldı" $C.Warning $G.Shield }
        }))
$prot.Actions.Controls.Add((New-Button 'Eksikleri Temizle' $G.Refresh 'Ghost' $C.Accent 170 40 {
            # Yalnızca kopyası da olmayan kayıtlar; kopyası olanlar bildirimdeki Kurtar / Sil ile sonuçlanır.
            $missing = @(Get-ProtectedEntries | Where-Object { (Get-ProtectedState $_) -eq 'missing' -and -not (Test-ProtectedCopy $_) } | ForEach-Object { $_.path })
            if ($missing.Count -eq 0) { Show-Toast 'Listede eksik dosya yok'; return }
            [void](Remove-Protection $missing)
            Update-All
            Show-Toast "$($missing.Count) eksik kayıt listeden çıkarıldı"
        }))

$protCard = New-Card 100 10
Add-Dock $prot.Page $protCard 'Fill'
$protGrid = New-Grid
[void]$protGrid.AddCheck()
[void]$protGrid.AddText('ext', 'TÜR', 64, $false)
[void]$protGrid.AddText('path', 'DOSYA YOLU', 0, $true)
[void]$protGrid.AddText('date', 'KORUNMA TARİHİ', 170, $false)
[void]$protGrid.AddText('status', 'DURUM', 190, $false)
$protGrid.Columns['date'].DefaultCellStyle.ForeColor = $C.Muted
$protGrid.Add_CellDoubleClick({ param($s, $e) if ($e.RowIndex -ge 0) { Open-InExplorer (Resolve-ProtectedPath ([string]$protGrid.Rows[$e.RowIndex].Tag)) } })
Add-Dock $protCard $protGrid 'Fill'

function Get-ProtectedStatus {
    param($Entry)
    $hasCopy = Test-ProtectedCopy $Entry
    switch (Get-ProtectedState $Entry) {
        'missing' { if ($hasCopy) { return @('Silinmiş · kurtarılabilir', $C.Danger) } else { return @('Bulunamadı', $C.Muted) } }
        'offline' { return @('Sürücü bağlı değil', $C.Muted) }
    }
    if ($script:CopyErrors.ContainsKey([string]$Entry.path)) { return @($(if ($hasCopy) { 'Kopya güncellenemedi' } else { 'Kopya alınamadı' }), $C.Warning) }
    if ($hasCopy) { return @('Kopyası saklanıyor', $C.Success) }
    return @('Kopyalanıyor…', $C.Accent2)
}

function Update-ProtectedGrid {
    $checked = Get-CheckedPaths $protGrid
    $protGrid.Rows.Clear()
    $entries = @(Get-ProtectedEntries)
    foreach ($e in $entries) {
        $status = Get-ProtectedStatus $e
        $date = [string]$e.protectedDate
        try { $date = ([datetime]$e.protectedDate).ToString('dd.MM.yyyy HH:mm') } catch { }
        $i = $protGrid.Rows.Add(($checked -contains $e.path), [System.IO.Path]::GetExtension($e.path), $e.path, $date, $status[0])
        $protGrid.Rows[$i].Tag = [string]$e.path
        $protGrid.Rows[$i].Cells['status'].Style.ForeColor = $status[1]
    }
    $protGrid.ClearSelection()
    if ($entries.Count -gt 0) { $prot.Subtitle.Text = "Otomatik silinmez · kopyalar $(Format-Size (Get-VaultSize))" }
    else { $prot.Subtitle.Text = 'Bu dosyalar otomatik silinmez ve birer kopyaları saklanır.' }
}
#endregion

#region Korunan dosya nöbeti: kopyaları günceller, silinenleri bildirir
$script:CopyErrors = @{}      # yol -> { Message, RetryAt }
$script:CopyJob = $null
$script:GuardBusy = $false

function Update-LostAlert {
    $script:Lost = @(Get-LostEntries)
    $n = $script:Lost.Count
    $script:NavItems['protected'].Badge = $n
    if ($n -gt 0) {
        $e = $script:Lost[0]
        $name = [System.IO.Path]::GetFileName($e.path)
        $folder = [System.IO.Path]::GetDirectoryName([string]$e.path)
        if (-not [System.IO.Path]::IsPathRooted([string]$e.path)) { $folder = "short-term-files\$folder".TrimEnd('\') }
        $alertTitle.Text = if ($n -gt 1) { "Korunan dosya silinmiş (1/$n): $name" } else { "Korunan dosya silinmiş: $name" }
        $alertSub.Text = "Kopyası saklanıyor ($(Format-Size ([double]$e.copySize))) · $folder"
        $btnRestoreAll.Visible = ($n -gt 1)
    }
    Update-AlertLayout
}
$form.Add_Resize({ Update-AlertLayout })

function Invoke-RestoreFlow {
    param([object[]]$Entries)
    if ($script:GuardBusy -or $Entries.Count -eq 0) { return }
    $script:GuardBusy = $true
    $done = 0
    $errors = @()
    $form.Enabled = $false
    try {
        foreach ($e in $Entries) {
            $alertTitle.Text = "Kurtarılıyor: $([System.IO.Path]::GetFileName($e.path))"
            try { Restore-ProtectedFile $e -OnWait { Wait-Ui 30 }; $done++ }
            catch {
                $errors += $_.Exception.Message
                Write-Log "Kurtarma hatasi: $($e.path) - $($_.Exception.Message)"
            }
        }
    }
    finally { $form.Enabled = $true; $script:GuardBusy = $false }
    Update-All
    if ($errors) { Show-Toast "Kurtarılamadı: $($errors[0])" $C.Danger $G.Warn }
    else { Show-Toast $(if ($done -gt 1) { "$done dosya eski yerlerine geri kondu" } else { 'Dosya eski yerine geri kondu · koruma sürüyor' }) $C.Success $G.Restore }
}

function Invoke-ForgetFlow {
    if ($script:GuardBusy -or $script:Lost.Count -eq 0) { return }
    $script:GuardBusy = $true
    try {
        $e = $script:Lost[0]
        $recycle = (Get-Config).useRecycleBin
        $name = [System.IO.Path]::GetFileName($e.path)
        $text = if ($recycle) { "`"$name`" dosyasının saklanan kopyası Geri Dönüşüm Kutusu'na atılacak ve koruması kaldırılacak." }
        else { "`"$name`" dosyasının saklanan son kopyası kalıcı olarak silinecek. Bu işlem geri alınamaz." }
        if ([System.Windows.Forms.MessageBox]::Show($form, $text, 'Kopyayı sil', 'OKCancel', 'Warning', 'Button2') -ne 'OK') { return }
        Remove-LostFile $e $recycle
        Show-Toast $(if ($recycle) { "Kopya Geri Dönüşüm Kutusu'na atıldı" } else { 'Kopya kalıcı olarak silindi' }) $C.Warning $G.Delete
    }
    catch {
        Write-Log "Kopya silme hatasi: $($_.Exception.Message)"
        Show-Toast "Silinemedi: $($_.Exception.Message)" $C.Danger $G.Warn
    }
    finally { $script:GuardBusy = $false }
    Update-All
}

# Pencere önde değilken Windows bildirimi gösterir; tıklanınca uygulama öne gelir.
$script:Tray = New-Object System.Windows.Forms.NotifyIcon
$script:Tray.Icon = $form.Icon
$script:Tray.Text = $script:AppTitle
$showApp = {
    if ($form.WindowState -eq 'Minimized') { $form.WindowState = 'Normal' }
    $form.Activate()
    $script:Tray.Visible = $false
}
$script:Tray.Add_BalloonTipClicked($showApp)
$script:Tray.Add_Click($showApp)
$form.Add_Activated({ $script:Tray.Visible = $false })

function Show-LostNotification {
    param([object[]]$Entries)
    if ([System.Windows.Forms.Form]::ActiveForm) { return }
    $text = if ($Entries.Count -gt 1) { "$($Entries.Count) korunan dosya silindi. Kopyaları saklanıyor." }
    else { "$([System.IO.Path]::GetFileName($Entries[0].path)) silindi. Kopyası saklanıyor." }
    $script:Tray.Visible = $true
    $script:Tray.ShowBalloonTip(10000, 'Korunan dosya silindi', "$text Kurtarmak veya silmek için tıklayın.", 'Warning')
}

function Set-CopyError {
    param([string]$Path, [string]$Message)
    $old = $script:CopyErrors[$Path]
    if (-not $old -or $old.Message -ne $Message) { Write-Log "Koruma kopyasi alinamadi: $Path - $Message" }
    $script:CopyErrors[$Path] = @{ Message = $Message; RetryAt = (Get-Date).AddMinutes(1) }
}

# Kopyalar sırayla, arka planda alınır; pencere bu sırada donmaz.
function Step-CopyQueue {
    if ($script:CopyJob) {
        if (-not $script:CopyJob.Copy.Task.IsCompleted) { return $true }
        $job = $script:CopyJob
        $script:CopyJob = $null
        try { Complete-ProtectedCopy $job; $script:CopyErrors.Remove($job.Path) }
        catch { Set-CopyError $job.Path $_.Exception.Message }
        Update-ProtectedGrid
    }
    foreach ($e in Get-ProtectedEntries) {
        $err = $script:CopyErrors[[string]$e.path]
        if ($err -and (Get-Date) -lt $err.RetryAt) { continue }
        try {
            if (-not (Test-CopyNeeded $e)) { continue }
            $script:CopyJob = Start-ProtectedCopy $e
            return $true
        }
        catch { Set-CopyError ([string]$e.path) $_.Exception.Message; Update-ProtectedGrid }
    }
    return $false
}

$script:GuardTimer = New-Object System.Windows.Forms.Timer
$script:GuardTimer.Interval = 300
$script:GuardTimer.Add_Tick({
        if ($script:GuardBusy) { return }
        $script:GuardBusy = $true
        try {
            $before = @($script:Lost | ForEach-Object { $_.path })
            $now = @(Get-LostEntries)
            $new = @($now | Where-Object { $before -notcontains $_.path })
            if ($new.Count -gt 0 -or $now.Count -ne $before.Count) {
                Update-All
                if ($new.Count -gt 0) { Show-LostNotification $new }
            }
            $script:GuardTimer.Interval = $(if (Step-CopyQueue) { 300 } else { 4000 })
        }
        catch { Write-Log "Koruma denetimi hatasi: $($_.Exception.Message)" }
        finally { $script:GuardBusy = $false }
    })
#endregion

#region Sayfa: Klasörler
$fold = New-Page 'folders' 'Klasörler' 'short-term-files dışında takip edilecek klasörleri ekleyin.'
$fold.Actions.Controls.Add((New-Button 'Klasör Ekle' $G.Add 'Solid' $C.Accent 150 40 {
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
            $dlg.Description = 'Takip edilecek klasörü seçin. İçindeki dosyalar da süreleri dolunca size sorulur ve temizlenir.'
            $dlg.ShowNewFolderButton = $true
            $dl = Join-Path $env:USERPROFILE 'Downloads'
            if (Test-Path -LiteralPath $dl) { $dlg.SelectedPath = $dl }
            if ($dlg.ShowDialog($form) -ne 'OK') { return }
            $problem = Add-ManagedFolder $dlg.SelectedPath
            if ($problem) { Show-Toast $problem $C.Warning $G.Warn; return }
            Update-All
            $cfg = Get-Config
            Show-Toast "Klasör eklendi · içindeki dosyalar $($cfg.warningDays) gün sonra incelemenize sunulacak" $C.Success $G.Folder
        }))
$fold.Actions.Controls.Add((New-Button 'Takipten Çıkar' $G.Clear 'Outline' $C.Danger 170 40 {
            $paths = @(Get-CheckedPaths $foldGrid | Where-Object { $_ -ne '__base__' })
            if ($paths.Count -eq 0) { Show-Toast 'Takipten çıkarmak için eklediğiniz bir klasörü seçin' $C.Warning $G.Warn; return }
            $ans = [System.Windows.Forms.MessageBox]::Show("$($paths.Count) klasör takipten çıkarılacak.`n`nKlasörler ve içindeki dosyalar silinmez; yalnızca artık denetlenmez.", 'Klasörler', 'OKCancel', 'Question')
            if ($ans -ne 'OK') { return }
            Remove-ManagedFolder $paths
            Update-All
            Show-Toast "$($paths.Count) klasör takipten çıkarıldı" $C.Warning $G.Folder
        }))

$foldInfo = New-Card 72 0
$foldInfo.Width = 980
$foldInfo.Fill = [StfcUi.Gfx]::Mix($C.Card, $C.Accent2, 0.10)
$foldInfo.BorderColor = [StfcUi.Gfx]::Mix($C.Border, $C.Accent2, 0.35)
$foldInfoGlyph = New-Label $G.Info (New-UiFont 14 ([StfcUi.Theme]::IconFamily)) ([StfcUi.Theme]::Tint($C.Accent2, 0.2)) 'MiddleCenter'
$foldInfoGlyph.SetBounds(14, 0, 40, 72)
$foldInfo.Controls.Add($foldInfoGlyph)
$foldInfoText = New-Label 'Eklenen klasördeki dosyaların süresi, klasörün eklendiği andan başlar. Mevcut dosyalar hemen silinmez; önce incelemenize sunulur. Sistem klasörleri, sürücü kökleri ve Masaüstü''nün tamamı eklenemez.' (New-UiFont 9.5) $C.Text 'MiddleLeft'
$foldInfoText.SetBounds(58, 4, 900, 64)
$foldInfoText.Anchor = 'Top,Left,Right'
$foldInfo.Controls.Add($foldInfoText)
Add-Dock $fold.Page $foldInfo 'Top'
Add-Spacer $fold.Page 16

$foldCard = New-Card 100 10
Add-Dock $fold.Page $foldCard 'Fill'
$foldGrid = New-Grid
[void]$foldGrid.AddCheck()
[void]$foldGrid.AddText('name', 'KLASÖR', 200, $false)
[void]$foldGrid.AddText('path', 'KONUM', 0, $true)
[void]$foldGrid.AddText('files', 'DOSYA', 80, $false)
[void]$foldGrid.AddText('size', 'BOYUT', 96, $false)
[void]$foldGrid.AddText('added', 'EKLENME', 130, $false)
$foldGrid.Columns['path'].DefaultCellStyle.ForeColor = $C.Muted
$foldGrid.Columns['added'].DefaultCellStyle.ForeColor = $C.Muted
$foldGrid.Columns['size'].DefaultCellStyle.Alignment = 'MiddleRight'
$foldGrid.Add_CellDoubleClick({
        param($s, $e)
        if ($e.RowIndex -lt 0) { return }
        $tag = [string]$foldGrid.Rows[$e.RowIndex].Tag
        $path = if ($tag -eq '__base__') { $script:BaseFolder } else { $tag }
        Start-Process explorer.exe -ArgumentList "`"$path`""
    })
Add-Dock $foldCard $foldGrid 'Fill'

function Update-FoldersGrid {
    $foldGrid.Rows.Clear()
    $rows = @([pscustomobject]@{ Tag = '__base__'; Name = 'short-term-files (ana)'; Path = $script:BaseFolder; Added = '—'; Root = $script:BaseFolder.TrimEnd('\'); Missing = $false })
    foreach ($e in $script:Config.extraFolders) {
        $added = '—'
        try { $added = ([datetime]$e.addedAt).ToString('dd.MM.yyyy') } catch { }
        $rows += [pscustomobject]@{ Tag = $e.path; Name = (Split-Path -Leaf $e.path); Path = $e.path; Added = $added; Root = $e.path.TrimEnd('\'); Missing = -not (Test-Path -LiteralPath $e.path -PathType Container) }
    }
    foreach ($r in $rows) {
        $files = @($script:Files | Where-Object { $_.Root -eq $r.Root })
        $size = ($files | Measure-Object -Property Size -Sum).Sum
        $count = if ($r.Missing) { 'Bulunamadı' } else { "$($files.Count)" }
        $i = $foldGrid.Rows.Add($false, $r.Name, $r.Path, $count, (Format-Size $size), $r.Added)
        $foldGrid.Rows[$i].Tag = $r.Tag
        if ($r.Tag -eq '__base__') { $foldGrid.Rows[$i].Cells['name'].Style.ForeColor = [StfcUi.Theme]::Tint($C.Accent, 0.3) }
        if ($r.Missing) { $foldGrid.Rows[$i].Cells['files'].Style.ForeColor = $C.Warning }
    }
    $foldGrid.ClearSelection()
    $n = @($script:Config.extraFolders).Count
    $fold.Subtitle.Text = if ($n -gt 0) { "short-term-files ile birlikte $n ek klasör takip ediliyor." } else { 'short-term-files dışında takip edilecek klasörleri ekleyin.' }
}
#endregion

#region Sayfa: Ayarlar
$set = New-Page 'settings' 'Ayarlar' 'Süreleri ve silme davranışını kendinize göre ayarlayın.'
$set.Page.AutoScroll = $true   # alçak pencerede Kaydet düğmesine ulaşılabilsin

# Etiketler her zaman satırdaki düğme/anahtarların arkasında kalır; dar pencerede üstlerini örtmez.
function New-SettingRow {
    param($Parent, [string]$Title, [string]$Desc, [int]$Y, [int]$Width = 560)
    $t = New-Label $Title (New-UiFont 11 'Segoe UI Semibold')
    $t.SetBounds(22, $Y, [math]::Min(520, $Width), 26)
    $Parent.Controls.Add($t)
    $t.SendToBack()
    $d = New-Label $Desc (New-UiFont 9.5) $C.Muted 'TopLeft'
    $d.SetBounds(22, $Y + 28, $Width, 22)
    $Parent.Controls.Add($d)
    $d.SendToBack()
}

function New-DayInput {
    param($Parent, [int]$Y)
    $n = New-Object System.Windows.Forms.NumericUpDown
    $n.Minimum = 1
    $n.Maximum = 365
    $n.Font = New-UiFont 13 'Segoe UI Semibold'
    $n.BackColor = $C.CardHi
    $n.ForeColor = $C.Text
    $n.BorderStyle = 'None'
    $n.TextAlign = 'Center'
    $n.SetBounds(820, $Y + 6, 84, 30)
    $n.Anchor = 'Top,Right'
    $Parent.Controls.Add($n)
    $u = New-Label 'gün' (New-UiFont 10) $C.Muted
    $u.SetBounds(912, $Y + 6, 40, 30)
    $u.Anchor = 'Top,Right'
    $Parent.Controls.Add($u)
    $n
}

# Kartlar, sağa sabitlenen kontroller doğru konumlansın diye içerikleri eklendikten sonra yerleştirilir.
$durCard = New-Card 230 0
$durCard.Width = 980
New-SettingRow $durCard 'Uyarı süresi' 'Bu kadar gün eski dosyalar için inceleme penceresi açılır.' 22
$numWarn = New-DayInput $durCard 22
$sep = New-Object System.Windows.Forms.Panel
$sep.BackColor = $C.Border
$sep.SetBounds(22, 92, 936, 1)
$sep.Anchor = 'Top,Left,Right'
$durCard.Controls.Add($sep)
New-SettingRow $durCard 'Otomatik silme süresi' 'Bu kadar gün eski dosyalar (korunanlar hariç) oturum açılışında otomatik silinir.' 112
$numDel = New-DayInput $durCard 112
$durPreview = New-Label '' (New-UiFont 9.5 'Segoe UI Semibold') ([StfcUi.Theme]::Tint($C.Accent, 0.35)) 'MiddleLeft'
$durPreview.SetBounds(22, 178, 900, 30)
$durCard.Controls.Add($durPreview)
Add-Dock $set.Page $durCard 'Top'

function Update-DurationPreview {
    $w = [int]$numWarn.Value
    $d = [int]$numDel.Value
    if ($d -le $w) {
        $durPreview.Text = '⚠  Otomatik silme süresi, uyarı süresinden büyük olmalı.'
        $durPreview.ForeColor = $C.Danger
    }
    else {
        $durPreview.Text = "0–$($w - 1) gün: yeni   ›   $w–$($d - 1) gün: inceleme   ›   $d+ gün: otomatik silinir"
        $durPreview.ForeColor = [StfcUi.Theme]::Tint($C.Accent, 0.35)
    }
}
$numWarn.Add_ValueChanged({ Update-DurationPreview })
$numDel.Add_ValueChanged({ Update-DurationPreview })

Add-Spacer $set.Page 16
$recCard = New-Card 182 0
$recCard.Width = 980
New-SettingRow $recCard "Geri Dönüşüm Kutusu'nu kullan" 'Açıkken silinen dosyalar kalıcı olarak silinmek yerine Geri Dönüşüm Kutusu''na taşınır.' 22
$togRecycle = New-Object StfcUi.Toggle
$togRecycle.SetBounds(892, 34, 50, 26)
$togRecycle.Anchor = 'Top,Right'
$recCard.Controls.Add($togRecycle)
$sep2 = New-Object System.Windows.Forms.Panel
$sep2.BackColor = $C.Border
$sep2.SetBounds(22, 92, 936, 1)
$sep2.Anchor = 'Top,Left,Right'
$recCard.Controls.Add($sep2)
New-SettingRow $recCard 'Oturum açılışında her zaman göster' 'Kapalıyken uygulama yalnızca kararınızı bekleyen dosya olduğunda açılır.' 110
$togStartup = New-Object StfcUi.Toggle
$togStartup.SetBounds(892, 122, 50, 26)
$togStartup.Anchor = 'Top,Right'
$recCard.Controls.Add($togStartup)
Add-Dock $set.Page $recCard 'Top'

Add-Spacer $set.Page 16
$themeCard = New-Card 90 0
$themeCard.Width = 980
# Düğmeler sağa yaslı: en dar pencerede bile açıklamanın bittiği yerden sonra başlarlar (çakışma olmaz).
New-SettingRow $themeCard 'Tema' 'Uygulama seçilen temayla yeniden açılır.' 20 320
$script:ThemeButtons = @()
$themeDefs = @(@('dark', 'Gece', $G.Moon, 600), @('light', 'Gündüz', $G.Sun, 718), @('system', 'Sistem', $G.Monitor, 836))
foreach ($td in $themeDefs) {
    $tb = New-Button $td[1] $td[2] 'Ghost' $C.Accent 110 40 { Set-AppTheme ([string]$this.Tag) }
    $tb.Tag = $td[0]
    $tb.Selected = ($script:ThemeSetting -eq $td[0])
    $tb.SetBounds($td[3], 25, 110, 40)
    $tb.Anchor = 'Top,Right'
    $themeCard.Controls.Add($tb)
    $tb.BringToFront()
    $script:ThemeButtons += $tb
}
Add-Dock $set.Page $themeCard 'Top'

Add-Spacer $set.Page 12
$setBar = New-Object System.Windows.Forms.FlowLayoutPanel
$setBar.Height = 44
$setBar.WrapContents = $false
Add-Dock $set.Page $setBar 'Top'
$btnSave = New-Button 'Kaydet' $G.Check 'Solid' $C.Accent 140 42 {
    if ($numDel.Value -le $numWarn.Value) {
        Show-Toast 'Otomatik silme süresi, uyarı süresinden büyük olmalı' $C.Danger $G.Warn
        return
    }
    Save-Config ([pscustomobject]@{ warningDays = [int]$numWarn.Value; deletionDays = [int]$numDel.Value; useRecycleBin = $togRecycle.Checked; showOnStartup = $togStartup.Checked })
    Update-All
    Show-Toast 'Ayarlar kaydedildi'
}
$btnSave.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
$setBar.Controls.Add($btnSave)
$btnDefaults = New-Button 'Varsayılanlar' $G.Refresh 'Ghost' $C.Accent 150 42 {
    $numWarn.Value = 7
    $numDel.Value = 14
    $togRecycle.Checked = $false
    $togStartup.Checked = $true
}
$btnDefaults.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
$setBar.Controls.Add($btnDefaults)
$btnDeskLink = New-Button 'Masaüstü kısayolu' $G.Link 'Ghost' $C.Accent 190 42 {
    Install-Shortcuts -Desktop -StartMenu
    Show-Toast 'Masaüstüne kısayol oluşturuldu'
}
$btnDeskLink.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
$setBar.Controls.Add($btnDeskLink)
$btnFolderIcon = New-Button 'Klasör simgesi' $G.Folder 'Ghost' $C.Accent 170 42 {
    if (Set-FolderIcon) { Show-Toast 'Klasör simgesi uygulandı (masaüstü yenilenince görünür)' }
    else { Show-Toast 'Klasör simgesi uygulanamadı' $C.Danger $G.Warn }
}
$btnFolderIcon.Margin = New-Object System.Windows.Forms.Padding(0)
$setBar.Controls.Add($btnFolderIcon)

function Set-AppTheme {
    param([string]$Theme)
    if ($Theme -eq $script:ThemeSetting) { return }
    foreach ($tb in $script:ThemeButtons) { $tb.Selected = ($tb.Tag -eq $Theme) }
    Save-Config ([pscustomobject]@{ theme = $Theme })
    Write-Log "Tema degistirildi: $Theme"
    Show-Toast 'Tema uygulanıyor…' $C.Accent $G.Settings
    Wait-Ui 700
    $script:RelaunchExe = $script:AppExe
    $script:RelaunchArgs = ''
    $form.Close()
}

function Update-SettingsView {
    $numDel.Value = [math]::Min(365, [math]::Max(1, $script:Config.deletionDays))
    $numWarn.Value = [math]::Min(365, [math]::Max(1, $script:Config.warningDays))
    $togRecycle.Checked = $script:Config.useRecycleBin
    $togStartup.Checked = $script:Config.showOnStartup
    Update-DurationPreview
}
#endregion

#region Sayfa: Geçmiş
$logPage = New-Page 'log' 'Geçmiş' 'Son işlemler (en yenisi en altta)'
$logPage.Actions.Controls.Add((New-Button 'Dosyayı Aç' $G.Open 'Ghost' $C.Accent 140 40 {
            if (Test-Path -LiteralPath $script:LogFile) { Start-Process notepad.exe -ArgumentList "`"$script:LogFile`"" }
        }))
$logPage.Actions.Controls.Add((New-Button 'Yenile' $G.Refresh 'Ghost' $C.Accent 120 40 { Update-LogView }))

$logCard = New-Card 100 18
Add-Dock $logPage.Page $logCard 'Fill'
$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.ReadOnly = $true
$txtLog.BorderStyle = 'None'
$txtLog.BackColor = $C.Card
$txtLog.ForeColor = $C.Text
$txtLog.Font = New-UiFont 9.5 'Consolas'
$txtLog.DetectUrls = $false
Add-Dock $logCard $txtLog 'Fill'
[StfcUi.Native]::DarkTheme($txtLog)

function Update-LogView {
    $txtLog.Clear()
    if (-not (Test-Path -LiteralPath $script:LogFile)) { $txtLog.Text = 'Henüz kayıt yok.'; return }
    $lines = Get-Content -LiteralPath $script:LogFile -Encoding UTF8 -Tail 400
    $txtLog.SuspendLayout()
    foreach ($line in $lines) {
        if ($line.Length -gt 22 -and $line[19] -eq ' ') {
            $txtLog.SelectionColor = $C.Muted
            $txtLog.AppendText($line.Substring(0, 19) + '   ')
            $msg = $line.Substring(22)
        }
        else { $msg = $line }
        $color = if ($msg -match 'hata|hatasi') { $C.Warning }
        elseif ($msg -match '^(Otomatik silindi|Silindi)') { [StfcUi.Theme]::Tint($C.Danger, 0.25) }
        elseif ($msg -match '^Korumaya|^Koruma') { $C.Success }
        elseif ($msg -match '^(Config|Baslangic|Uyari)') { [StfcUi.Theme]::Tint($C.Accent2, 0.2) }
        else { $C.Text }
        $txtLog.SelectionColor = $color
        $txtLog.AppendText($msg + "`n")
    }
    $txtLog.ResumeLayout()
    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.ScrollToCaret()
}
#endregion

#region Sayfa: Hakkında
$about = New-Page 'about' 'Hakkında' 'Geçici dosyalarınızı akıllıca yönetin.'
$hero = New-Card 170 30
$hero.Fill = Get-HeroColor 1
$hero.Fill2 = Get-HeroColor 2
$hero.BorderColor = [StfcUi.Gfx]::Mix($C.Border, $C.Accent, 0.4)
Add-Dock $about.Page $hero 'Top'
$heroTitle = New-Label 'Kısa Süreli Dosya Temizleyici' (New-UiFont 22 'Segoe UI Semibold') ([System.Drawing.Color]::White)
$heroTitle.Height = 46
Add-Dock $hero $heroTitle 'Top'
$heroVer = New-Label "Sürüm $script:AppVersion  ·  MIT Lisansı  ·  Umut Zaif" (New-UiFont 10) ([System.Drawing.Color]::FromArgb(220, 225, 255))
$heroVer.Height = 26
Add-Dock $hero $heroVer 'Top'
$heroDesc = New-Label 'Masaüstündeki short-term-files klasörüne bıraktığınız dosyaları takip eder; süresi yaklaşanları size sorar, süresi dolanları otomatik temizler.' (New-UiFont 10.5) ([System.Drawing.Color]::FromArgb(235, 238, 255)) 'TopLeft'
$heroDesc.Height = 50
Add-Dock $hero $heroDesc 'Top'

Add-Spacer $about.Page 18
$updCard = New-Card 104 0
$updCard.Width = 1020
$updIcon = New-Label $G.Sync (New-UiFont 20 ([StfcUi.Theme]::IconFamily)) $C.Muted 'MiddleCenter'
$updIcon.SetBounds(20, 24, 56, 56)
$updCard.Controls.Add($updIcon)
$updTitle = New-Label "Sürüm $script:AppVersion" (New-UiFont 13 'Segoe UI Semibold')
$updTitle.SetBounds(88, 22, 440, 30)
$updCard.Controls.Add($updTitle)
$updSub = New-Label 'Güncellemeler denetleniyor…' (New-UiFont 9.5) $C.Muted
$updSub.SetBounds(88, 54, 440, 26)
$updCard.Controls.Add($updSub)
$btnUpdCheck = New-Button 'Denetle' $G.Refresh 'Ghost' $C.Accent 130 42 { Start-UpdateCheck }
$btnUpdCheck.SetBounds(712, 31, 130, 42)
$btnUpdCheck.Anchor = 'Top,Right'
$updCard.Controls.Add($btnUpdCheck)
$btnUpdInstall = New-Button 'Güncelle' $G.Download 'Solid' $C.Success 150 42 { Start-UpdateInstall }
$btnUpdInstall.SetBounds(852, 31, 150, 42)
$btnUpdInstall.Anchor = 'Top,Right'
$btnUpdInstall.Visible = $false
$updCard.Controls.Add($btnUpdInstall)
Add-Dock $about.Page $updCard 'Top'
# Dar pencerede metinler düğmelerin üstüne taşmasın
foreach ($l in @($updTitle, $updSub)) { $l.Anchor = 'Top,Left' }
$btnUpdCheck.Add_LocationChanged({ foreach ($l in @($updTitle, $updSub)) { $l.Width = [math]::Max(0, $btnUpdCheck.Left - $l.Left - [StfcUi.Theme]::S(8)) } })

Add-Spacer $about.Page 18
$steps = New-Object System.Windows.Forms.TableLayoutPanel
$steps.Height = 132
$steps.ColumnCount = 3
$steps.RowCount = 1
for ($i = 0; $i -lt 3; $i++) { [void]$steps.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 33.33))) }
[void]$steps.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
Add-Dock $about.Page $steps 'Top'
$stepDefs = @(
    @('1 · Bırak', 'Geçici dosyalarınızı short-term-files klasörüne atın; alt klasörler de taranır.', $C.Accent2),
    @('2 · İncele', 'Uyarı süresi dolan dosyalar için oturum açılışında İnceleme ekranı açılır.', $C.Warning),
    @('3 · Temizlen', 'Otomatik silme süresini aşan ve korunmayan dosyalar sessizce silinir.', $C.Success)
)
for ($i = 0; $i -lt 3; $i++) {
    $sc = New-Card 100 20
    $sc.Dock = 'Fill'
    $sc.Margin = New-Object System.Windows.Forms.Padding(0, 0, $(if ($i -lt 2) { 16 } else { 0 }), 0)
    $steps.Controls.Add($sc, $i, 0)
    $st = New-Label $stepDefs[$i][0] (New-UiFont 12 'Segoe UI Semibold') $stepDefs[$i][2]
    $st.Height = 30
    Add-Dock $sc $st 'Top'
    $sd = New-Label $stepDefs[$i][1] (New-UiFont 9.5) $C.Muted 'TopLeft'
    Add-Dock $sc $sd 'Fill'
}

Add-Spacer $about.Page 18
$linkBar = New-Object System.Windows.Forms.FlowLayoutPanel
$linkBar.Height = 44
$linkBar.WrapContents = $false
Add-Dock $about.Page $linkBar 'Top'
$btnRepo = New-Button 'GitHub deposu' $G.Link 'Soft' $C.Accent 170 42 { Start-Process $script:RepoUrl }
$btnRepo.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
$linkBar.Controls.Add($btnRepo)
$btnIssue = New-Button 'Sorun bildir' $G.Bug 'Ghost' $C.Accent 150 42 { Start-Process "$script:RepoUrl/issues" }
$btnIssue.Margin = New-Object System.Windows.Forms.Padding(0)
$linkBar.Controls.Add($btnIssue)
#endregion

#region Güncelleme
function Get-NotesSummary {
    param([string]$Notes)
    foreach ($line in ($Notes -split "`n")) {
        $t = ($line -replace '^[\s#>*\-]+', '' -replace '\*\*', '').Trim()
        if ($t) { return $t }
    }
    return ''
}

function Set-UpdateState {
    param([string]$State, [string]$Detail = '')
    $script:UpdateState = $State
    $btnUpdCheck.Enabled = ($State -notin 'checking', 'downloading')
    $btnUpdInstall.Enabled = ($State -eq 'available')
    $btnUpdInstall.Visible = ($State -in 'available', 'downloading')
    $btnDashUpdate.Visible = ($State -in 'available', 'downloading')
    $btnDashUpdate.Enabled = ($State -eq 'available')
    switch ($State) {
        'checking' {
            $updIcon.Text = $G.Sync; $updIcon.ForeColor = $C.Muted
            $updTitle.Text = "Sürüm $script:AppVersion"
            $updSub.Text = 'Güncellemeler denetleniyor…'
        }
        'current' {
            $updIcon.Text = $G.Check; $updIcon.ForeColor = $C.Success
            $updTitle.Text = "Sürüm $script:AppVersion · Güncel"
            $updSub.Text = "En son sürümü kullanıyorsunuz · son denetim $(Get-Date -Format 'HH:mm')"
        }
        'available' {
            $v = $script:Release.Version
            $updIcon.Text = $G.Download; $updIcon.ForeColor = $C.Success
            $updTitle.Text = "Yeni sürüm $v hazır"
            $summary = Get-NotesSummary $script:Release.Notes
            $updSub.Text = "Kullandığınız sürüm $script:AppVersion" + $(if ($summary) { " · $summary" } else { '' })
            $btnUpdInstall.Text = 'Güncelle'
            $btnDashUpdate.Text = "Güncelle · v$v"
        }
        'downloading' {
            $updIcon.Text = $G.Download; $updIcon.ForeColor = $C.Accent
            $updSub.Text = "Sürüm $($script:Release.Version) indiriliyor… ayarlarınız ve dosyalarınız korunur."
            $btnUpdInstall.Text = 'İndiriliyor…'
            $btnDashUpdate.Text = 'Güncelleniyor…'
        }
        'error' {
            $updIcon.Text = $G.Warn; $updIcon.ForeColor = $C.Warning
            $updTitle.Text = "Sürüm $script:AppVersion"
            $updSub.Text = $(if ($Detail) { $Detail } else { 'Güncellemeler denetlenemedi. İnternet bağlantınızı kontrol edip yeniden deneyin.' })
        }
    }
}

# GitHub'daki son sürümü arayüzü dondurmadan denetler (istek arka planda, sonuç zamanlayıcıyla okunur).
function Start-UpdateCheck {
    if ($script:UpdateState -in 'checking', 'downloading') { return }
    Set-UpdateState 'checking'
    try {
        $script:UpdateClient = New-UpdateClient
        $script:UpdateTask = $script:UpdateClient.DownloadStringTaskAsync($script:UpdateApi)
        $script:UpdatePoll.Start()
    }
    catch { Set-UpdateState 'error' }
}

$script:UpdatePoll = New-Object System.Windows.Forms.Timer
$script:UpdatePoll.Interval = 200
$script:UpdatePoll.Add_Tick({
        $t = $script:UpdateTask
        if (-not $t -or -not $t.IsCompleted) { return }
        $script:UpdatePoll.Stop()
        $script:UpdateTask = $null
        try { $script:UpdateClient.Dispose() } catch { }
        if ($t.IsFaulted) {
            $ex = $t.Exception.InnerException
            # 404: henüz yayınlanmış bir sürüm yok, yani kullanılan sürüm güncel
            if ($ex -is [System.Net.WebException] -and $ex.Response -and [int]$ex.Response.StatusCode -eq 404) { Set-UpdateState 'current' }
            else { Set-UpdateState 'error' }
            return
        }
        try {
            $script:Release = Read-ReleaseInfo $t.Result
            if ($script:Release.Available) {
                Set-UpdateState 'available'
                Write-Log "Yeni surum mevcut: $($script:Release.Version)"
            }
            else { Set-UpdateState 'current' }
        }
        catch { Set-UpdateState 'error' }
    })

function Start-UpdateInstall {
    if ($script:UpdateState -ne 'available' -or -not $script:Release) { return }
    $ans = [System.Windows.Forms.MessageBox]::Show(
        "Sürüm $($script:Release.Version) indirilip kurulacak ve uygulama yeniden başlatılacak.`n`nAyarlarınız, korunan dosya listeniz ve klasördeki dosyalarınız korunur.",
        'Güncelleme', 'OKCancel', 'Information')
    if ($ans -ne 'OK') { return }
    Set-UpdateState 'downloading'
    $script:UpdateZip = Join-Path ([System.IO.Path]::GetTempPath()) ("stfc-$($script:Release.Version)-" + [guid]::NewGuid().ToString('N') + '.zip')
    try {
        $script:DownloadClient = New-UpdateClient
        $script:DownloadTask = $script:DownloadClient.DownloadFileTaskAsync($script:Release.ZipUrl, $script:UpdateZip)
        $script:DownloadPoll.Start()
    }
    catch { Set-UpdateState 'available'; Show-Toast 'İndirme başlatılamadı' $C.Danger $G.Warn }
}

$script:DownloadPoll = New-Object System.Windows.Forms.Timer
$script:DownloadPoll.Interval = 200
$script:DownloadPoll.Add_Tick({
        $t = $script:DownloadTask
        if (-not $t -or -not $t.IsCompleted) { return }
        $script:DownloadPoll.Stop()
        $script:DownloadTask = $null
        try { $script:DownloadClient.Dispose() } catch { }
        if ($t.IsFaulted) {
            Set-UpdateState 'available'
            Show-Toast 'Güncelleme indirilemedi. İnternet bağlantınızı kontrol edin.' $C.Danger $G.Warn
            return
        }
        try {
            $v = Install-UpdateFromZip $script:UpdateZip
            Show-Toast "Sürüm $v kuruldu · uygulama yeniden başlatılıyor" $C.Success $G.Check
            Wait-Ui 1200
            $script:RelaunchExe = $script:AppExe
            $script:RelaunchArgs = ''
            $form.Close()
        }
        catch {
            Set-UpdateState 'available'
            [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Güncelleme', 'OK', 'Warning') | Out-Null
        }
    })
#endregion

#region Veri yenileme
function Update-Dashboard {
    $files = $script:Files
    $warn = @($files | Where-Object { $_.Stage -eq 'warning' })
    $soon = @($warn | Where-Object { $_.DaysLeft -le 2 })
    $fresh = @($files | Where-Object { $_.Stage -eq 'fresh' }).Count
    $expired = @($files | Where-Object { $_.Stage -eq 'expired' }).Count
    $protectedFiles = @($files | Where-Object { $_.Stage -eq 'protected' }).Count
    $totalSize = ($files | Measure-Object -Property Size -Sum).Sum

    $tileTotal.Value = "$($files.Count)"
    $tileTotal.Sub = "Toplam $(Format-Size $totalSize)"
    $tileWarn.Value = "$($warn.Count)"
    $tileWarn.Sub = "$($script:Config.warningDays)+ gün eski, kararınızı bekliyor"
    $tileSoon.Value = "$($soon.Count + $expired)"
    $tileSoon.Sub = '2 gün içinde otomatik silinecek'
    $tileProt.Value = "$protectedFiles"
    $tileProt.Sub = if ($protectedFiles -gt 0) { "Kopyaları saklanıyor · $(Format-Size (Get-VaultSize))" } else { 'Otomatik silmeden muaf' }

    $stats = Get-CleanupStats
    if ($stats.TotalFiles -gt 0) {
        $tileSaved.Value = Format-Size $stats.TotalBytes
        $tileSaved.Sub = "$($stats.TotalFiles) dosya temizlendi · bu ay $(Format-Size $stats.MonthBytes)"
    }
    else {
        $tileSaved.Value = '0 MB'
        $tileSaved.Sub = 'Silinen dosyaların boyutu burada birikir'
    }

    $lifeBar.SetData(
        [int[]]@($fresh, ($warn.Count - $soon.Count), ($soon.Count + $expired), $protectedFiles),
        [System.Drawing.Color[]]@($C.Accent2, $C.Warning, $C.Danger, $C.Success),
        [string[]]@('Yeni', 'İncelemede', 'Kritik', 'Korunan'))

    $upGrid.Rows.Clear()
    foreach ($f in @($warn | Sort-Object DaysLeft, Name | Select-Object -First 12)) {
        $left = Get-LeftInfo $f
        $i = $upGrid.Rows.Add($f.Extension, $f.RelPath, $left[0])
        $upGrid.Rows[$i].Tag = $f.FullName
        $upGrid.Rows[$i].Cells['left'].Style.ForeColor = $left[1]
    }
    $upGrid.ClearSelection()
    $upEmpty.Visible = ($warn.Count -eq 0)
    $upGrid.Visible = ($warn.Count -gt 0)
    $upAll.Visible = ($warn.Count -gt 0)

    $script:NavItems['review'].Badge = $warn.Count
    $dash.Subtitle.Text = "Klasörün anlık durumu · son tarama $(Get-Date -Format 'HH:mm')"
}

function Update-All {
    $script:Config = Get-Config
    $script:Files = @(Get-ManagedFiles -Config $script:Config)
    $script:FileIndex = @{}
    foreach ($f in $script:Files) { $script:FileIndex[$f.FullName] = $f }
    Update-Dashboard
    Update-ReviewGrid
    Update-ProtectedGrid
    Update-LostAlert
    Update-FoldersGrid
    if ($script:CurrentPage -eq 'log') { Update-LogView }
}

function Update-TaskStatus {
    $script:TaskInfo = $null
    try { $script:TaskInfo = Get-TaskInfo } catch { }
    if ($script:TaskInfo) {
        $autoState.Text = 'Etkin'
        $autoState.ForeColor = $C.Success
        $autoLast.Text = if ($script:TaskInfo.LastRun) { "Son çalışma: $($script:TaskInfo.LastRun.ToString('dd.MM.yyyy HH:mm'))" } else { 'Henüz çalışmadı' }
        if ($script:TaskInfo.IsCurrent) {
            $autoDesc.Text = if ($script:Config.showOnStartup) { 'Oturum açıldığında uygulama PowerShell penceresi olmadan açılır; süresi dolan dosyalar temizlenir.' }
            else { 'Oturum açıldığında süresi dolanlar temizlenir; uygulama yalnızca incelenecek dosya varsa açılır.' }
            $autoBtn.Text = 'Kapat'
            $autoBtn.Kind = 'Outline'
            $autoBtn.Accent = $C.Danger
            $sideDot.ForeColor = $C.Success
            $sideStatusText.Text = 'Etkin · açılışta başlar'
        }
        else {
            $autoState.ForeColor = $C.Warning
            if ($script:TaskInfo.BelongsHere) {
                $autoDesc.Text = 'Eski bir sürümle kurulmuş. Uygulamanın yeni sürümüyle açılması için güncelleyin.'
                $autoBtn.Text = 'Güncelle'
            }
            else {
                $autoDesc.Text = 'Otomatik başlatma başka bir klasördeki kopyaya bağlı. Bu kopyayı kullanmak için buraya taşıyın.'
                $autoBtn.Text = 'Bu kopyaya taşı'
            }
            $autoBtn.Kind = 'Solid'
            $autoBtn.Accent = $C.Warning
            $sideDot.ForeColor = $C.Warning
            $sideStatusText.Text = if ($script:TaskInfo.BelongsHere) { 'Etkin · güncelleme gerekli' } else { 'Başka bir kopyada etkin' }
        }
    }
    else {
        $autoState.Text = 'Kapalı'
        $autoState.ForeColor = $C.Danger
        $autoDesc.Text = 'Kurulduğunda, oturum her açıldığında uygulama açılır ve süresi dolan dosyalar temizlenir.'
        $autoLast.Text = ''
        $autoBtn.Text = 'Otomatik başlatmayı kur'
        $autoBtn.Kind = 'Solid'
        $autoBtn.Accent = $C.Accent
        $sideDot.ForeColor = $C.Danger
        $sideStatusText.Text = 'Kapalı'
    }
}
#endregion

#region Kurulum sihirbazı (ilk açılış)
function Show-SetupDialog {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Kurulum'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.ShowInTaskbar = $false
    $dlg.StartPosition = 'CenterParent'
    $dlg.AutoScaleMode = 'None'
    $dlg.ClientSize = New-Object System.Drawing.Size(560, 540)
    $dlg.BackColor = $C.Bg
    $dlg.ForeColor = $C.Text
    $dlg.Font = New-UiFont 9.5
    $dlg.Icon = $form.Icon
    $script:WizDlg = $dlg
    $dlg.Add_HandleCreated({ [StfcUi.Native]::StyleWindow($this.Handle, $C.Bg) })

    $hero = New-Card 150 0
    $hero.SetBounds(20, 20, 520, 150)
    $hero.Fill = Get-HeroColor 1
    $hero.Fill2 = Get-HeroColor 2
    $hero.BorderColor = [StfcUi.Gfx]::Mix($C.Border, $C.Accent, 0.4)
    $dlg.Controls.Add($hero)
    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.SetBounds(26, 36, 76, 76)
    $pic.SizeMode = 'Zoom'
    $pic.BackColor = [System.Drawing.Color]::Transparent
    $pic.Image = Get-AppImage
    $hero.Controls.Add($pic)
    $t = New-Label 'Hoş geldiniz!' (New-UiFont 18 'Segoe UI Semibold') ([System.Drawing.Color]::White)
    $t.SetBounds(120, 30, 380, 40)
    $hero.Controls.Add($t)
    $cfg = Get-Config
    $d = New-Label "short-term-files klasörüne bıraktığınız dosyalar $($cfg.warningDays) gün sonra size sorulur, $($cfg.deletionDays) gün sonra otomatik temizlenir." (New-UiFont 10) ([System.Drawing.Color]::FromArgb(230, 234, 255)) 'TopLeft'
    $d.SetBounds(122, 72, 380, 60)
    $hero.Controls.Add($d)

    $opts = New-Card 238 0
    $opts.SetBounds(20, 186, 520, 238)
    $dlg.Controls.Add($opts)
    $rows = @(
        @('autostart', 'Oturum açılışında başlat', 'Bilgisayar açıldığında uygulama açılır ve süresi dolanları temizler.'),
        @('desktop', 'Masaüstüne kısayol ekle', 'Uygulamayı masaüstündeki kısayoldan tek tıkla açın.'),
        @('foldericon', 'Klasöre özel simge ver', 'short-term-files klasörü masaüstünde kolayca fark edilsin.')
    )
    $script:WizToggles = @{}
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $y = 18 + $i * 72
        $rt = New-Label $rows[$i][1] (New-UiFont 10.5 'Segoe UI Semibold')
        $rt.SetBounds(20, $y, 380, 24)
        $opts.Controls.Add($rt)
        $rd = New-Label $rows[$i][2] (New-UiFont 9) $C.Muted 'TopLeft'
        $rd.SetBounds(20, $y + 25, 400, 36)
        $opts.Controls.Add($rd)
        $tg = New-Object StfcUi.Toggle
        $tg.SetBounds(450, $y + 8, 50, 26)
        $tg.Checked = $true
        $opts.Controls.Add($tg)
        $script:WizToggles[$rows[$i][0]] = $tg
    }

    if (-not (Test-AtDesktopTarget)) {
        $loc = New-Label "Uygulama Masaüstü\short-term-files klasörüne kurulacak." (New-UiFont 9 'Segoe UI Semibold') $C.Warning
        $loc.SetBounds(22, 432, 520, 24)
        $dlg.Controls.Add($loc)
    }

    $script:WizardChoice = $null
    $later = New-Button 'Şimdi değil' '' 'Ghost' $C.Accent 150 44 { $script:WizardChoice = @(); $script:WizDlg.Close() }
    $later.SetBounds(214, 470, 150, 44)
    $dlg.Controls.Add($later)
    $ok = New-Button 'Kur' $G.Check 'Solid' $C.Accent 160 44 {
        $script:WizardChoice = @($script:WizToggles.Keys | Where-Object { $script:WizToggles[$_].Checked })
        if ($script:WizardChoice.Count -eq 0) { $script:WizardChoice = @('none') }
        $script:WizDlg.Close()
    }
    $ok.SetBounds(380, 470, 160, 44)
    $dlg.Controls.Add($ok)

    $scale = [StfcUi.Theme]::Scale
    if ([math]::Abs($scale - 1) -gt 0.01) { $dlg.Scale((New-Object System.Drawing.SizeF($scale, $scale))) }
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
    return $script:WizardChoice
}

function Invoke-SetupWizard {
    $choice = Show-SetupDialog
    if ($null -eq $choice -or $choice.Count -eq 0) {
        Save-Config ([pscustomobject]@{ setupDone = $true })
        Write-Log 'Kurulum sihirbazi atlandi'
        return
    }
    $options = @($choice | Where-Object { $_ -ne 'none' })
    if (-not (Test-AtDesktopTarget)) {
        try {
            $target = Copy-AppToDesktop
            $script:RelaunchExe = Join-Path $target $script:AppExeName
            $script:RelaunchArgs = '/setup:' + $(if ($options) { $options -join ',' } else { 'none' })
            Save-Config ([pscustomobject]@{ setupDone = $true })
            $form.Close()
        }
        catch { [System.Windows.Forms.MessageBox]::Show("Kurulum başarısız: $($_.Exception.Message)", 'Hata', 'OK', 'Error') | Out-Null }
        return
    }
    $errors = Invoke-Setup -Options $options -AllowElevation
    Update-TaskStatus
    if ($errors) { Show-Toast ($errors -join ' · ') $C.Warning $G.Warn }
    else { Show-Toast 'Kurulum tamamlandı' }
}
#endregion

#region Başlatma
$form.Add_Load({
        Update-All
        Update-SettingsView
        if ($Startup -and $script:StartupPending -gt 0) { Show-Page 'review' } else { Show-Page 'dash' }
    })

$form.Add_Shown({
        if ($Startup) {
            $form.TopMost = $true
            $form.Activate()
            $form.TopMost = $false
        }
        if ($script:AutoDeleted -gt 0) { Show-Toast "Süresi dolan $($script:AutoDeleted) dosya otomatik temizlendi" $C.Accent2 $G.Clock }
        if ($script:SetupErrors) { Show-Toast ($script:SetupErrors -join ' · ') $C.Warning $G.Warn }
        # Görev Zamanlayıcı sorgusu yavaş olabilir; pencere çizildikten sonra çalıştır.
        $deferred = New-Object System.Windows.Forms.Timer
        $deferred.Interval = 150
        $deferred.Add_Tick({
                $this.Stop()
                Update-TaskStatus
                Start-UpdateCheck
                # Bu klasörde eski sürümle kurulmuş görevi yeni exe'ye taşı (başka konumdaki kurulumlara dokunma)
                if ($script:TaskInfo -and -not $script:TaskInfo.IsCurrent -and $script:TaskInfo.BelongsHere) {
                    try { Install-CleanupTask; Update-TaskStatus }
                    catch { Write-Log "Gorev otomatik guncellenemedi: $($_.Exception.Message)" }
                }
                if (-not $Startup -and -not $script:Config.setupDone) { Invoke-SetupWizard }
            })
        $deferred.Start()
        $script:GuardTimer.Start()
    })

$form.Add_FormClosed({
        if ($Startup) { Write-Log 'Inceleme penceresi kapatildi' }
        # Hemen kapatılsa bile yeni korunan dosyaların kopyası alınsın (en fazla 500 MB; kalanı sonraki açılışta)
        $script:GuardTimer.Stop()
        $script:Tray.Dispose()
        $form.Hide()
        if ($script:CopyJob) {
            $job = $script:CopyJob
            $script:CopyJob = $null
            if ($job.Copy.In.Length -le 500MB) { try { Complete-ProtectedCopy $job } catch { Write-Log "Koruma kopyasi alinamadi: $($job.Path) - $($_.Exception.Message)" } }
        }
        Sync-ProtectedCopies -MaxBytes 500MB
        try { $script:InstanceMutex.ReleaseMutex() } catch { }
    })

[StfcUi.Native]::DarkTheme($content)
# Yüksek DPI: tüm yerleşimi ekran ölçeğine göre büyüt (yazı tipleri zaten DPI'a göre çizilir)
$scale = [StfcUi.Theme]::Scale
if ([math]::Abs($scale - 1) -gt 0.01) { $form.Scale((New-Object System.Drawing.SizeF($scale, $scale))) }
$form.MinimumSize = New-Object System.Drawing.Size([StfcUi.Theme]::S(1060), [StfcUi.Theme]::S(700))
[void]$form.ShowDialog()
try { $script:InstanceMutex.ReleaseMutex() } catch { }
# Kurulum masaüstüne taşındıysa yeni konumdaki uygulamayı başlat
if ($script:RelaunchExe) {
    if ($script:RelaunchArgs) { Start-Process -FilePath $script:RelaunchExe -ArgumentList $script:RelaunchArgs }
    else { Start-Process -FilePath $script:RelaunchExe }
}
#endregion
