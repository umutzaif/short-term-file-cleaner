# Kısa Süreli Dosya Temizleyici - ortak çekirdek
# MainApp.ps1, Install.ps1, Uninstall.ps1 ve build\Build.ps1 tarafından dot-source edilir.
# Not: Tüm dosya işlemleri -LiteralPath kullanır; köşeli parantez içeren adlar ([ ]) joker karakter sayılmaz.

$script:AppVersion    = '3.5.0'
$script:AppTitle      = 'Kısa Süreli Dosya Temizleyici'
$script:RepoUrl       = 'https://github.com/umutzaif/short-term-file-cleaner'
$script:UpdateApi     = 'https://api.github.com/repos/umutzaif/short-term-file-cleaner/releases/latest'
$script:SystemFolder  = $PSScriptRoot
$script:BaseFolder    = Split-Path -Parent $PSScriptRoot
$script:AssetsFolder  = Join-Path $script:SystemFolder 'assets'
$script:AppIcon       = Join-Path $script:AssetsFolder 'app.ico'
$script:AppPng        = Join-Path $script:AssetsFolder 'app.png'
$script:FolderIcon    = Join-Path $script:AssetsFolder 'folder.ico'
$script:ConfigFile    = Join-Path $script:SystemFolder 'config.json'
$script:ProtectedFile = Join-Path $script:SystemFolder 'protected-files.json'
$script:ProtectedBackup = Join-Path $script:SystemFolder 'protected-files.bak.json'
$script:VaultFolder   = Join-Path $script:SystemFolder 'vault'
$script:LogFile       = Join-Path $script:SystemFolder 'cleanup.log'
$script:StatsFile     = Join-Path $script:SystemFolder 'stats.json'
$script:AppExeName    = 'Dosya Temizleyici.exe'
$script:AppExe        = Join-Path $script:BaseFolder $script:AppExeName
$script:TaskName      = 'ShortTermFileCleaner'
$script:ShortcutName  = 'Kısa Süreli Dosya Temizleyici.lnk'
$script:StartMenuLink = Join-Path ([Environment]::GetFolderPath('Programs')) $script:ShortcutName
$script:DesktopLink   = Join-Path ([Environment]::GetFolderPath('Desktop')) $script:ShortcutName

# Kök klasörde uygulamaya ait olan, taramaya hiçbir zaman dahil edilmeyen ve korunamayan öğeler
$script:AppDirs  = @('.system', '.git', '.github')
$script:AppFiles = @($script:AppExeName, '.gitignore', 'desktop.ini')
# Eski sürümlerin kökte bıraktığı uygulama dosyaları (koruma listesinden temizlenir)
$script:LegacyRootFiles = @('MainApp.ps1', 'README.md', 'LICENSE', 'CHANGELOG.md', '.gitignore', 'cleanup.log')
$script:DataFiles = @('config.json', 'protected-files.json', 'protected-files.bak.json', 'protected-files.corrupt.json', 'vault', 'cleanup.log', 'error.log', 'stats.json')

#region Log
function Write-Log {
    param([string]$Message)
    $line = '{0} - {1}{2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message, [Environment]::NewLine
    try { [System.IO.File]::AppendAllText($script:LogFile, $line, [System.Text.Encoding]::UTF8) } catch { }
}

function Invoke-LogRotation {
    param([long]$MaxBytes = 1MB, [int]$KeepLines = 3000)
    try {
        $item = Get-Item -LiteralPath $script:LogFile -ErrorAction Stop
        if ($item.Length -gt $MaxBytes) {
            $lines = Get-Content -LiteralPath $script:LogFile -Encoding UTF8 -Tail $KeepLines
            [System.IO.File]::WriteAllLines($script:LogFile, [string[]]$lines, (New-Object System.Text.UTF8Encoding $true))
        }
    }
    catch { }
}
#endregion

#region Yapılandırma ve koruma listesi
function Write-JsonFile {
    param([string]$Path, $Data)
    $json = $Data | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($Path, $json, (New-Object System.Text.UTF8Encoding $false))
}

function Get-Config {
    $cfg = [ordered]@{ warningDays = 7; deletionDays = 14; useRecycleBin = $false; showOnStartup = $true; setupDone = $false; theme = 'dark'; extraFolders = @() }
    if (Test-Path -LiteralPath $script:ConfigFile) {
        try {
            $json = Get-Content -LiteralPath $script:ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($key in @($cfg.Keys)) {
                if ($null -ne $json.$key) { $cfg[$key] = $json.$key }
            }
        }
        catch { Write-Log 'Config okunamadi, varsayilan degerler kullaniliyor' }
    }
    [pscustomobject]@{
        warningDays   = [int]$cfg.warningDays
        deletionDays  = [int]$cfg.deletionDays
        useRecycleBin = [bool]$cfg.useRecycleBin
        showOnStartup = [bool]$cfg.showOnStartup
        setupDone     = [bool]$cfg.setupDone
        theme         = $(if (@('dark', 'light', 'system') -contains [string]$cfg.theme) { [string]$cfg.theme } else { 'dark' })
        extraFolders  = @($cfg.extraFolders | Where-Object { $_ -and $_.path } | ForEach-Object {
                [pscustomobject]@{ path = [string]$_.path; addedAt = [string]$_.addedAt }
            })
    }
}

# Verilen alanları mevcut yapılandırmanın üzerine yazar (verilmeyen alanlar korunur).
function Save-Config {
    param($Config)
    $cfg = Get-Config
    foreach ($p in $Config.PSObject.Properties) {
        if ($cfg.PSObject.Properties[$p.Name]) { $cfg.($p.Name) = $p.Value }
    }
    Write-JsonFile $script:ConfigFile ([ordered]@{
            warningDays   = [int]$cfg.warningDays
            deletionDays  = [int]$cfg.deletionDays
            useRecycleBin = [bool]$cfg.useRecycleBin
            showOnStartup = [bool]$cfg.showOnStartup
            setupDone     = [bool]$cfg.setupDone
            theme         = [string]$cfg.theme
            extraFolders  = @($cfg.extraFolders)
            lastModified  = (Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz')
        })
}

function Get-RelativePath {
    param([string]$FullPath)
    $prefix = $script:BaseFolder.TrimEnd('\') + '\'
    if ($FullPath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return $FullPath.Substring($prefix.Length) }
    return $FullPath
}

function Test-InBaseFolder {
    param([string]$FullPath)
    $prefix = $script:BaseFolder.TrimEnd('\') + '\'
    return $FullPath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
}

function Test-PathUnder {
    param([string]$Child, [string]$Parent)
    $c = $Child.TrimEnd('\'); $p = $Parent.TrimEnd('\')
    return ($c -ieq $p) -or $c.StartsWith($p + '\', [StringComparison]::OrdinalIgnoreCase)
}

# Taranan kök klasörler: ana short-term-files + kullanıcının eklediği klasörler (var olanlar).
function Get-ManagedRoots {
    param($Config = (Get-Config))
    $roots = @([pscustomobject]@{ Path = $script:BaseFolder.TrimEnd('\'); IsBase = $true; Label = 'short-term-files'; AddedAt = $null })
    foreach ($e in $Config.extraFolders) {
        $path = ([string]$e.path).TrimEnd('\')
        if (-not (Test-Path -LiteralPath $path -PathType Container)) { continue }
        $added = $null
        try { $added = [datetime]$e.addedAt } catch { }
        $roots += [pscustomobject]@{ Path = $path; IsBase = $false; Label = (Split-Path -Leaf $path); AddedAt = $added }
    }
    return $roots
}

# Dosya, yönetilen klasörlerden birinin içinde mi? (silme ve koruma için güvenlik denetimi)
function Test-InManagedFolder {
    param([string]$FullPath)
    if (Test-InBaseFolder $FullPath) { return $true }
    foreach ($r in Get-ManagedRoots) {
        if (-not $r.IsBase -and $FullPath.StartsWith($r.Path + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# Koruma kayıtları: ana klasördekiler göreli, ek klasördekiler tam yol olarak saklanır.
function Resolve-ProtectedPath {
    param([string]$Path)
    if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
    return (Join-Path $script:BaseFolder $Path)
}

# Eklenecek klasör güvenli mi? Sorun yoksa $null, varsa açıklama döner.
function Test-FolderAllowed {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) { return 'Klasör bulunamadı.' }
    $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($full -ieq ([System.IO.Path]::GetPathRoot($full)).TrimEnd('\')) { return 'Bir sürücünün tamamı eklenemez; içinde bir klasör seçin.' }
    foreach ($exact in @([Environment]::GetFolderPath('UserProfile'), [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'))) {
        if ($exact -and $full -ieq $exact.TrimEnd('\')) { return 'Bu klasörün tamamı eklenemez; içinde bir alt klasör seçin.' }
    }
    foreach ($tree in @($env:SystemRoot, [Environment]::GetFolderPath('ProgramFiles'), [Environment]::GetFolderPath('ProgramFilesX86'),
            [Environment]::GetFolderPath('CommonApplicationData'), [Environment]::GetFolderPath('ApplicationData'),
            [Environment]::GetFolderPath('LocalApplicationData'))) {
        if ($tree -and (Test-PathUnder $full $tree)) { return 'Sistem ve program klasörleri eklenemez.' }
    }
    if ((Test-PathUnder $full $script:BaseFolder) -or (Test-PathUnder $script:BaseFolder $full)) {
        return 'Bu klasör short-term-files ile iç içe; zaten takip ediliyor.'
    }
    foreach ($e in (Get-Config).extraFolders) {
        if ((Test-PathUnder $full $e.path) -or (Test-PathUnder $e.path $full)) { return 'Bu klasör (veya bir üst/alt klasörü) zaten ekli.' }
    }
    return $null
}

function Add-ManagedFolder {
    param([string]$Path)
    $problem = Test-FolderAllowed $Path
    if ($problem) { return $problem }
    $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
    $cfg = Get-Config
    $list = @($cfg.extraFolders) + @([pscustomobject]@{ path = $full; addedAt = (Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz') })
    Save-Config ([pscustomobject]@{ extraFolders = $list })
    Write-Log "Klasor eklendi: $full"
    return $null
}

function Remove-ManagedFolder {
    param([string[]]$Paths)
    $cfg = Get-Config
    $list = @($cfg.extraFolders | Where-Object { $Paths -notcontains $_.path })
    Save-Config ([pscustomobject]@{ extraFolders = $list })
    foreach ($p in $Paths) { Write-Log "Klasor takipten cikarildi: $p" }
}

# Uygulamanın kendi dosyası mı? (bu dosyalar listelenmez, silinmez, korunamaz)
function Test-SystemPath {
    param([string]$RelativePath)
    $rel = $RelativePath.TrimStart('\')
    $first = ($rel -split '\\')[0]
    if ($script:AppDirs -contains $first) { return $true }
    if ($rel -notmatch '\\' -and $script:AppFiles -contains $rel) { return $true }
    return $false
}

# Liste okunamazsa yedeğinden okunur. İkisi de okunamazsa ProtectedListBroken işaretlenir;
# bu durumda hiçbir dosya silinmez (korunan bir dosya korumasız sanılmasın diye).
function Read-ProtectedRaw {
    $found = $false
    foreach ($file in @($script:ProtectedFile, $script:ProtectedBackup)) {
        if (-not (Test-Path -LiteralPath $file)) { continue }
        $found = $true
        try {
            $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
            if (-not $data -or -not $data.PSObject.Properties['files']) { throw 'gecersiz icerik' }
            $script:ProtectedListBroken = $false
            return @($data.files | Where-Object { $_ -and $_.path })
        }
        catch {
            if (-not $script:ProtectedErrorLogged) {
                $script:ProtectedErrorLogged = $true
                Write-Log "Korunan dosya listesi okunamadi: $(Split-Path -Leaf $file) - $($_.Exception.Message)"
            }
        }
    }
    $script:ProtectedListBroken = $found
    return @()
}

function Get-ProtectedEntries {
    return @(Read-ProtectedRaw | Where-Object { -not (Test-SystemPath ([string]$_.path)) })
}

function Save-ProtectedEntries {
    param([object[]]$Entries)
    if ($script:ProtectedListBroken -and (Test-Path -LiteralPath $script:ProtectedFile)) {
        Copy-Item -LiteralPath $script:ProtectedFile -Destination (Join-Path $script:SystemFolder 'protected-files.corrupt.json') -Force -ErrorAction SilentlyContinue
    }
    # Önce yedek, sonra asıl liste yazılır: yazma yarıda kesilse bile biri her zaman sağlam kalır.
    $data = @{ files = @($Entries) }
    Write-JsonFile $script:ProtectedBackup $data
    Write-JsonFile $script:ProtectedFile $data
    $script:ProtectedListBroken = $false
}

function Add-Protection {
    param([string[]]$FullPaths)
    $entries = New-Object System.Collections.ArrayList
    foreach ($e in Get-ProtectedEntries) { [void]$entries.Add($e) }
    $added = 0
    foreach ($path in $FullPaths) {
        $rel = Get-RelativePath $path
        if (-not (Test-InManagedFolder $path) -or (Test-SystemPath $rel)) { continue }
        if (-not ($entries | Where-Object { $_.path -eq $rel })) {
            [void]$entries.Add([pscustomobject]@{
                    path          = $rel
                    protectedDate = (Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz')
                    reason        = 'Kullanici korumaya aldi'
                })
            Write-Log "Korumaya alindi: $rel"
            $added++
        }
    }
    Save-ProtectedEntries $entries.ToArray()
    return $added
}

# Korumayı ve saklanan kopyayı kaldırır. Dosyanın kendisi yerinde değilse kopya son nüshadır;
# o kayıtlara dokunulmaz (bkz. Remove-LostFile).
function Remove-Protection {
    param([string[]]$RelativePaths)
    $targets = @(Get-ProtectedEntries | Where-Object {
            $RelativePaths -contains $_.path -and ((Get-ProtectedState $_) -eq 'ok' -or -not (Test-ProtectedCopy $_))
        })
    if ($targets.Count -eq 0) { return 0 }
    $names = @($targets | ForEach-Object { $_.path })
    Save-ProtectedEntries @(Get-ProtectedEntries | Where-Object { $names -notcontains $_.path })
    foreach ($e in $targets) {
        $copy = Get-CopyPath $e
        if ($copy -and (Test-Path -LiteralPath $copy)) { Remove-Item -LiteralPath $copy -Force -ErrorAction SilentlyContinue }
        Write-Log "Koruma kaldirildi: $($e.path)"
    }
    return $targets.Count
}
#endregion

#region Korunan dosyaların kopyaları (.system\vault)
# Her korunan dosyanın bir kopyası <copyId>.dat olarak saklanır; koruma sürdükçe kopya da durur.
# copySize/copyWrite, kopyanın alındığı andaki dosyayı tanımlar: dosya değişirse kopya yenilenir.
function Get-CopyPath {
    param($Entry)
    if ([string]$Entry.copyId -notmatch '^[0-9a-f]{32}$') { return $null }
    return (Join-Path $script:VaultFolder "$($Entry.copyId).dat")
}

function Test-ProtectedCopy {
    param($Entry)
    $copy = Get-CopyPath $Entry
    return [bool]($copy -and (Test-Path -LiteralPath $copy -PathType Leaf))
}

# ok: dosya yerinde · missing: silinmiş/taşınmış · offline: sürücü bağlı değil (silinmiş sayılmaz)
function Get-ProtectedState {
    param($Entry)
    $path = Resolve-ProtectedPath $Entry.path
    if (Test-Path -LiteralPath $path -PathType Leaf) { return 'ok' }
    if (-not (Test-Path -LiteralPath ([System.IO.Path]::GetPathRoot($path)))) { return 'offline' }
    return 'missing'
}

# Silinmiş ama kopyasından kurtarılabilecek dosyalar.
function Get-LostEntries {
    return @(Get-ProtectedEntries | Where-Object { (Get-ProtectedState $_) -eq 'missing' -and (Test-ProtectedCopy $_) })
}

function Get-FileSignature {
    param([string]$Path)
    $f = New-Object System.IO.FileInfo($Path)
    return "$($f.Length)|$($f.LastWriteTimeUtc.Ticks)"
}

function Test-CopyNeeded {
    param($Entry)
    $path = Resolve-ProtectedPath $Entry.path
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    return -not (Test-ProtectedCopy $Entry) -or (Get-FileSignature $path) -ne "$($Entry.copySize)|$($Entry.copyWrite)"
}

function Get-VaultSize {
    if (-not (Test-Path -LiteralPath $script:VaultFolder)) { return [long]0 }
    return [long](Get-ChildItem -LiteralPath $script:VaultFolder -Filter '*.dat' -Force | Measure-Object -Property Length -Sum).Sum
}

# Dosyayı arka planda $Target'a kopyalar. Başka programda açık olan dosyalar da okunabilir.
function Start-FileCopy {
    param([string]$Source, [string]$Target)
    $size = (New-Object System.IO.FileInfo($Source)).Length
    $drive = [System.IO.Path]::GetPathRoot($Target)
    if ($drive -match '^[A-Za-z]:') {
        if ((New-Object System.IO.DriveInfo($drive)).AvailableFreeSpace - $size -lt 500MB) { throw 'diskte yeterli bos alan yok' }
    }
    $in = New-Object System.IO.FileStream($Source, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read,
        ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete), 1MB, $true)
    try { $out = New-Object System.IO.FileStream($Target, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None, 1MB, $true) }
    catch { $in.Dispose(); throw }
    return [pscustomobject]@{ In = $in; Out = $out; Task = $in.CopyToAsync($out, 1MB) }
}

function Complete-FileCopy {
    param($Copy)
    try {
        $Copy.Task.GetAwaiter().GetResult() | Out-Null
        $Copy.Out.Flush($true)
    }
    finally { $Copy.Out.Dispose(); $Copy.In.Dispose() }
}

function Start-ProtectedCopy {
    param($Entry)
    if (-not (Test-Path -LiteralPath $script:VaultFolder)) { New-Item -ItemType Directory -Path $script:VaultFolder -Force | Out-Null }
    $source = Resolve-ProtectedPath $Entry.path
    $id = [guid]::NewGuid().ToString('N')
    $temp = Join-Path $script:VaultFolder "$id.tmp"
    $signature = Get-FileSignature $source
    return [pscustomobject]@{ Path = [string]$Entry.path; Source = $source; Id = $id; Temp = $temp; Signature = $signature; Copy = (Start-FileCopy $source $temp) }
}

# Kopyayı kasaya yerleştirir. Eski kopya, yenisi listeye yazılana kadar silinmez.
function Complete-ProtectedCopy {
    param($Job)
    try {
        Complete-FileCopy $Job.Copy
        if (-not (Test-Path -LiteralPath $Job.Source -PathType Leaf)) { throw 'dosya kopyalanirken silindi' }
        if ((Get-FileSignature $Job.Source) -ne $Job.Signature) { throw 'dosya kopyalanirken degisti' }
        $entries = @(Get-ProtectedEntries)
        $entry = $entries | Where-Object { $_.path -eq $Job.Path } | Select-Object -First 1
        if (-not $entry) { return }   # bu sırada koruma kaldırıldı
        $oldCopy = Get-CopyPath $entry
        $newCopy = Join-Path $script:VaultFolder "$($Job.Id).dat"
        Move-Item -LiteralPath $Job.Temp -Destination $newCopy -ErrorAction Stop
        $parts = $Job.Signature -split '\|'
        $entry | Add-Member -NotePropertyName copyId -NotePropertyValue $Job.Id -Force
        $entry | Add-Member -NotePropertyName copySize -NotePropertyValue $parts[0] -Force
        $entry | Add-Member -NotePropertyName copyWrite -NotePropertyValue $parts[1] -Force
        Save-ProtectedEntries $entries
        if ($oldCopy -and (Test-Path -LiteralPath $oldCopy)) { Remove-Item -LiteralPath $oldCopy -Force -ErrorAction SilentlyContinue }
        Write-Log "Koruma kopyasi alindi: $($Job.Path)"
    }
    finally {
        if (Test-Path -LiteralPath $Job.Temp) { Remove-Item -LiteralPath $Job.Temp -Force -ErrorAction SilentlyContinue }
    }
}

# Eksik ve eskimiş kopyaları bekleyerek tamamlar (arayüz açık değilken).
function Sync-ProtectedCopies {
    param([long]$MaxBytes = [long]::MaxValue)
    foreach ($e in @(Get-ProtectedEntries)) {
        try {
            if (-not (Test-CopyNeeded $e)) { continue }
            $size = (New-Object System.IO.FileInfo((Resolve-ProtectedPath $e.path))).Length
            if ($size -gt $MaxBytes) { continue }
            $MaxBytes -= $size
            Complete-ProtectedCopy (Start-ProtectedCopy $e)
        }
        catch { Write-Log "Koruma kopyasi alinamadi: $($e.path) - $($_.Exception.Message)" }
    }
}

# Kopyayı eski yerine koyar; koruma ve kopya devam eder. -OnWait: beklerken arayüzü canlı tutar.
function Restore-ProtectedFile {
    param($Entry, [scriptblock]$OnWait)
    $target = Resolve-ProtectedPath $Entry.path
    if (Test-Path -LiteralPath $target) { return }
    $source = Get-CopyPath $Entry
    if (-not $source -or -not (Test-Path -LiteralPath $source)) { throw 'Saklanan kopya bulunamadı' }
    $dir = [System.IO.Path]::GetDirectoryName($target)
    [void][System.IO.Directory]::CreateDirectory($dir)
    $temp = Join-Path $dir ('~' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')
    try {
        $copy = Start-FileCopy $source $temp
        while ($OnWait -and -not $copy.Task.IsCompleted) { & $OnWait }
        Complete-FileCopy $copy
        [System.IO.File]::SetLastWriteTimeUtc($temp, (New-Object datetime([long]$Entry.copyWrite, [System.DateTimeKind]::Utc)))
        [System.IO.File]::Move($temp, $target)   # hedef bu arada oluştuysa üzerine yazmaz, hata verir
    }
    finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
    }
    Write-Log "Korunan dosya kurtarildi: $($Entry.path)"
}

# Silinmiş dosyanın kopyasını ve korumasını kaldırır. Geri Dönüşüm Kutusu açıksa kopya önce eski yerine
# taşınıp oradan kutuya atılır; böylece kutuda kendi adıyla görünür ve "Geri yükle" doğru yere koyar.
function Remove-LostFile {
    param($Entry, [bool]$Recycle)
    $target = Resolve-ProtectedPath $Entry.path
    if (Test-Path -LiteralPath $target) { throw 'Dosya yerine geri gelmiş; kopya silinmedi' }
    $copy = Get-CopyPath $Entry
    if ($copy -and (Test-Path -LiteralPath $copy)) {
        if ($Recycle) {
            $dir = [System.IO.Path]::GetDirectoryName($target)
            $created = New-Object System.Collections.Generic.List[string]
            for ($d = $dir; $d -and -not (Test-Path -LiteralPath $d); $d = [System.IO.Path]::GetDirectoryName($d)) { $created.Add($d) }
            [void][System.IO.Directory]::CreateDirectory($dir)
            [System.IO.File]::Move($copy, $target)
            try { Send-ToRecycleBin $target }
            catch {
                if (Test-Path -LiteralPath $target) { [System.IO.File]::Move($target, $copy) }
                throw
            }
            finally {
                foreach ($d in $created) { try { [System.IO.Directory]::Delete($d) } catch { } }
            }
        }
        else { Remove-Item -LiteralPath $copy -Force -ErrorAction Stop }
    }
    Save-ProtectedEntries @(Get-ProtectedEntries | Where-Object { $_.path -ne $Entry.path })
    Write-Log "Korunan dosyanin kopyasi silindi$(if ($Recycle) { ' (Geri Donusum Kutusu)' }): $($Entry.path)"
}
#endregion

#region Tarama
# Klasör ağacını gezer; uygulama dosyalarını, gizli/sistem öğelerini ve bağlantı noktalarını (junction) atlar.
function Get-ManagedItems {
    param($Root = (Get-ManagedRoots)[0])
    $stack = New-Object System.Collections.Stack
    $stack.Push($Root.Path)
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        $isRoot = ($dir -eq $Root.Path)
        $appRoot = $isRoot -and $Root.IsBase
        foreach ($item in Get-ChildItem -LiteralPath $dir -ErrorAction SilentlyContinue) {
            if ($item.PSIsContainer) {
                if ($appRoot -and $script:AppDirs -contains $item.Name) { continue }
                if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { continue }
                $stack.Push($item.FullName)
                $item
            }
            else {
                if ($appRoot -and $script:AppFiles -contains $item.Name) { continue }
                if ($item.Extension -eq '.ps1' -or $item.Name -eq 'README.md') { continue }
                $item
            }
        }
    }
}

# Dosyanın klasöre geliş zamanı: oluşturma ve değiştirme tarihlerinden yenisi.
# Böylece klasöre kopyalanan eski bir dosya hemen "süresi dolmuş" sayılmaz.
# -NotBefore: ek klasörlerde, klasörün eklendiği an (içindeki eski dosyalar hemen silinmesin diye).
function Get-FileArrival {
    param([System.IO.FileInfo]$File, $NotBefore)
    $t = if ($File.CreationTime -gt $File.LastWriteTime) { $File.CreationTime } else { $File.LastWriteTime }
    if ($NotBefore -and $NotBefore -gt $t) { return $NotBefore }
    return $t
}

function Get-ManagedFiles {
    param($Config = (Get-Config))
    $now = Get-Date
    $protected = @{}
    foreach ($e in Get-ProtectedEntries) { $protected[([string]$e.path).ToLowerInvariant()] = $true }

    foreach ($root in Get-ManagedRoots -Config $Config) {
    foreach ($f in Get-ManagedItems -Root $root) {
        if ($f.PSIsContainer) { continue }
        $rel = Get-RelativePath $f.FullName
        $age = ($now - (Get-FileArrival $f -NotBefore $root.AddedAt)).TotalDays
        $isProtected = $protected.ContainsKey($rel.ToLowerInvariant())
        $stage = if ($isProtected) { 'protected' }
        elseif ($age -ge $Config.deletionDays) { 'expired' }
        elseif ($age -ge $Config.warningDays) { 'warning' }
        else { 'fresh' }
        if ($root.IsBase) { $folder = Split-Path -Parent $rel }
        else {
            $sub = Split-Path -Parent $f.FullName.Substring($root.Path.Length + 1)
            $folder = $root.Label + $(if ($sub) { '\' + $sub } else { '' })
        }

        [pscustomobject]@{
            FullName  = $f.FullName
            RelPath   = $rel
            Root      = $root.Path
            Name      = $f.Name
            Folder    = $(if ($folder) { $folder } else { '' })
            Extension = $f.Extension
            Size      = $f.Length
            AgeDays   = $age
            DaysLeft  = [int][math]::Ceiling($Config.deletionDays - $age)
            Stage     = $stage
        }
    }
    }
}
#endregion

#region Temizlik istatistikleri
# Gerçekten silinen dosyaların toplam boyutu ve sayısı (.system\stats.json). Aylık döküm son 24 ay tutulur.
function Get-CleanupStats {
    $data = $null
    if (Test-Path -LiteralPath $script:StatsFile) {
        try { $data = Get-Content -LiteralPath $script:StatsFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    }
    $month = Get-Date -Format 'yyyy-MM'
    $months = @()
    if ($data -and $data.months) {
        $months = @($data.months | Where-Object { $_.month } | ForEach-Object {
                [pscustomobject]@{ month = [string]$_.month; bytes = [long]$_.bytes; files = [int]$_.files }
            })
    }
    $current = $months | Where-Object { $_.month -eq $month } | Select-Object -First 1
    [pscustomobject]@{
        TotalBytes = $(if ($data) { [long]$data.totalBytes } else { [long]0 })
        TotalFiles = $(if ($data) { [int]$data.totalFiles } else { 0 })
        Since      = $(if ($data -and $data.since) { [string]$data.since } else { '' })
        MonthBytes = $(if ($current) { $current.bytes } else { [long]0 })
        MonthFiles = $(if ($current) { $current.files } else { 0 })
        Months     = $months
    }
}

function Add-CleanupStats {
    param([long]$Bytes, [int]$Files)
    $stats = Get-CleanupStats
    $month = Get-Date -Format 'yyyy-MM'
    $months = New-Object System.Collections.ArrayList
    $found = $false
    foreach ($m in $stats.Months) {
        if ($m.month -eq $month) { $m.bytes += $Bytes; $m.files += $Files; $found = $true }
        [void]$months.Add([ordered]@{ month = $m.month; bytes = [long]$m.bytes; files = [int]$m.files })
    }
    if (-not $found) { [void]$months.Add([ordered]@{ month = $month; bytes = $Bytes; files = $Files }) }
    $kept = @($months | Sort-Object { $_.month } | Select-Object -Last 24)
    Write-JsonFile $script:StatsFile ([ordered]@{
            totalBytes = [long]($stats.TotalBytes + $Bytes)
            totalFiles = [int]($stats.TotalFiles + $Files)
            since      = $(if ($stats.Since) { $stats.Since } else { Get-Date -Format 'yyyy-MM-dd' })
            months     = $kept
        })
}
#endregion

#region Silme
function Send-ToRecycleBin {
    param([string]$FullPath)
    Add-Type -AssemblyName Microsoft.VisualBasic
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($FullPath,
        [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
        [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin)
}

function Remove-ManagedFile {
    param([string]$FullPath, [bool]$Recycle)
    if (-not (Test-InManagedFolder $FullPath)) { throw 'Dosya takip edilen klasorlerin disinda' }
    if (Test-SystemPath (Get-RelativePath $FullPath)) { throw 'Uygulama dosyalari silinemez' }
    if (-not (Test-Path -LiteralPath $FullPath -PathType Leaf)) { return $true }
    if ($Recycle) {
        Send-ToRecycleBin $FullPath
    }
    else {
        Remove-Item -LiteralPath $FullPath -Force -ErrorAction Stop
    }
    return -not (Test-Path -LiteralPath $FullPath)
}

# -OnProgress: her dosyadan sonra { param($Path, $Ok, $Error) } ile çağrılır (silme animasyonu için).
function Remove-Files {
    param([string[]]$Paths, [bool]$Recycle, [string]$Label = 'Silindi', [scriptblock]$OnProgress)
    $deleted = 0
    $freed = [long]0
    $failed = New-Object System.Collections.Generic.List[string]
    $protected = @(Get-ProtectedEntries | ForEach-Object { [string]$_.path })
    foreach ($path in $Paths) {
        $rel = Get-RelativePath $path
        $size = [long]0
        try { $size = (Get-Item -LiteralPath $path -Force -ErrorAction Stop).Length } catch { }
        $err = $null
        try {
            if ($script:ProtectedListBroken) { throw 'koruma listesi okunamadigi icin silme durduruldu' }
            if ($protected -contains $rel) { throw 'dosya korunuyor' }
            if (Remove-ManagedFile -FullPath $path -Recycle $Recycle) {
                $deleted++
                $freed += $size
                Write-Log "${Label}: $rel"
            }
            else { $err = 'dosya hala mevcut' }
        }
        catch { $err = $_.Exception.Message }
        if ($err) {
            $failed.Add("$rel ($err)")
            Write-Log "Silme hatasi: $rel - $err"
        }
        if ($OnProgress) { & $OnProgress $path (-not $err) $err }
    }
    if ($deleted -gt 0) {
        try { Add-CleanupStats -Bytes $freed -Files $deleted } catch { Write-Log "Istatistik kaydedilemedi: $($_.Exception.Message)" }
    }
    if ($Paths.Count -gt 0) {
        Write-Log "Silme islemi tamamlandi. Silinen: $deleted, Hata: $($failed.Count), Acilan alan: $freed bayt"
        [void](Remove-EmptyFolders)
    }
    [pscustomobject]@{ Deleted = $deleted; Freed = $freed; Failed = $failed.ToArray() }
}

function Remove-EmptyFolders {
    $removed = 0
    $dirs = @(Get-ManagedRoots | ForEach-Object { Get-ManagedItems -Root $_ } | Where-Object { $_.PSIsContainer } | Sort-Object { $_.FullName.Length } -Descending)
    foreach ($dir in $dirs) {
        if (Get-ChildItem -LiteralPath $dir.FullName -Force -ErrorAction SilentlyContinue | Select-Object -First 1) { continue }
        try {
            Remove-Item -LiteralPath $dir.FullName -Force -ErrorAction Stop
            Write-Log "Bos klasor silindi: $(Get-RelativePath $dir.FullName)"
            $removed++
        }
        catch { Write-Log "Bos klasor silme hatasi: $(Get-RelativePath $dir.FullName) - $($_.Exception.Message)" }
    }
    return $removed
}

function Invoke-AutoCleanup {
    param($Config = (Get-Config))
    $expired = @(Get-ManagedFiles -Config $Config | Where-Object { $_.Stage -eq 'expired' })
    if ($script:ProtectedListBroken) { Write-Log 'Otomatik silme atlandi: koruma listesi okunamiyor'; return 0 }
    if ($expired.Count -eq 0) { return 0 }
    Write-Log "Otomatik silme: $($expired.Count) dosya bulundu"
    $result = Remove-Files -Paths ($expired | ForEach-Object { $_.FullName }) -Recycle $Config.useRecycleBin -Label 'Otomatik silindi'
    return $result.Deleted
}
#endregion

#region Uygulama dosyası (exe), kısayollar, klasör simgesi
# .system\App.cs'den "Dosya Temizleyici.exe"yi derler (exe depoda hazır gelir; yalnızca eksikse gerekir).
function Build-AppExe {
    try {
        $csc = Join-Path ([System.Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
        $sma = [PSObject].Assembly.Location
        $src = Join-Path $script:SystemFolder 'App.cs'
        $out = & $csc /nologo /optimize+ /target:winexe /codepage:65001 "/win32icon:$script:AppIcon" "/out:$script:AppExe" `
            /reference:System.Windows.Forms.dll "/reference:$sma" $src 2>&1
        if ($LASTEXITCODE -ne 0) { throw ($out -join ' ') }
        return $true
    }
    catch {
        Write-Log "Uygulama derlenemedi: $($_.Exception.Message)"
        return $false
    }
}

function New-Shortcut {
    param([string]$Path, [string]$Arguments = '')
    try {
        $shell = New-Object -ComObject WScript.Shell
        $lnk = $shell.CreateShortcut($Path)
        $lnk.TargetPath = $script:AppExe
        $lnk.Arguments = $Arguments
        $lnk.WorkingDirectory = $script:BaseFolder
        $lnk.IconLocation = "$script:AppIcon,0"
        $lnk.Description = $script:AppTitle
        $lnk.Save()
        return $true
    }
    catch {
        Write-Log "Kisayol olusturulamadi: $Path - $($_.Exception.Message)"
        return $false
    }
}

function Install-Shortcuts {
    param([switch]$Desktop, [switch]$StartMenu)
    if ($StartMenu) { [void](New-Shortcut $script:StartMenuLink) }
    if ($Desktop) {
        if (New-Shortcut $script:DesktopLink) { Write-Log 'Masaustu kisayolu olusturuldu' }
    }
}

function Invoke-ShellRefresh {
    param([string]$Path)
    try {
        if (-not ('StfcShell.Notify' -as [type])) {
            Add-Type -Namespace StfcShell -Name Notify -MemberDefinition @'
[DllImport("shell32.dll", CharSet = CharSet.Unicode)]
public static extern void SHChangeNotify(int eventId, uint flags, string item1, IntPtr item2);
'@
        }
        if ($Path) { [StfcShell.Notify]::SHChangeNotify(0x00002000, 0x0005, $Path, [IntPtr]::Zero) }
        [StfcShell.Notify]::SHChangeNotify(0x08000000, 0x0000, $null, [IntPtr]::Zero)
    }
    catch { }
}

# Klasöre özel simge verir (desktop.ini). Klasör masaüstünde klasik sarı klasörden kolayca ayırt edilir.
function Set-FolderIcon {
    $ini = Join-Path $script:BaseFolder 'desktop.ini'
    try {
        if (Test-Path -LiteralPath $ini) { (Get-Item -LiteralPath $ini -Force).Attributes = 'Normal' }
        $content = "[.ShellClassInfo]`r`nIconResource=$script:FolderIcon,0`r`nInfoTip=Kısa süreli dosyalarınız - süresi dolanlar otomatik temizlenir`r`n"
        [System.IO.File]::WriteAllText($ini, $content, [System.Text.Encoding]::Unicode)
        (Get-Item -LiteralPath $ini -Force).Attributes = 'Hidden, System'
        $dir = Get-Item -LiteralPath $script:BaseFolder -Force
        $dir.Attributes = $dir.Attributes -bor [System.IO.FileAttributes]::ReadOnly
        Invoke-ShellRefresh $script:BaseFolder
        Write-Log 'Klasor simgesi uygulandi'
        return $true
    }
    catch {
        Write-Log "Klasor simgesi uygulanamadi: $($_.Exception.Message)"
        return $false
    }
}

function Remove-FolderIcon {
    $ini = Join-Path $script:BaseFolder 'desktop.ini'
    if (Test-Path -LiteralPath $ini) {
        (Get-Item -LiteralPath $ini -Force).Attributes = 'Normal'
        Remove-Item -LiteralPath $ini -Force -ErrorAction SilentlyContinue
        $dir = Get-Item -LiteralPath $script:BaseFolder -Force
        $dir.Attributes = $dir.Attributes -band (-bnot [System.IO.FileAttributes]::ReadOnly)
        Invoke-ShellRefresh $script:BaseFolder
    }
}

# Sistem klasörlerini gizler: kullanıcı klasörde yalnızca kendi dosyalarını ve uygulamayı görür.
function Set-AppAttributes {
    foreach ($name in @('.system', '.github', '.gitignore')) {
        $path = Join-Path $script:BaseFolder $name
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -LiteralPath $path -Force
            if (-not ($item.Attributes -band [System.IO.FileAttributes]::Hidden)) {
                $item.Attributes = $item.Attributes -bor [System.IO.FileAttributes]::Hidden
            }
        }
    }
}

# Eski sürümlerden kalanları düzenler (her açılışta çalışır, idempotent).
function Invoke-Migration {
    # v1'in kökte bıraktığı log
    $oldLog = Join-Path $script:BaseFolder 'cleanup.log'
    if (Test-Path -LiteralPath $oldLog) {
        try { Move-Item -LiteralPath $oldLog -Destination (Join-Path $script:SystemFolder 'cleanup-v1.log') -Force -ErrorAction Stop } catch { }
    }
    # Koruma listesinden uygulama dosyalarını çıkar
    $raw = @(Read-ProtectedRaw)
    $clean = @($raw | Where-Object {
            $p = [string]$_.path
            -not (Test-SystemPath $p) -and -not ($p -notmatch '\\' -and $script:LegacyRootFiles -contains $p)
        })
    if ($clean.Count -ne $raw.Count) {
        Save-ProtectedEntries $clean
        Write-Log "Koruma listesinden $($raw.Count - $clean.Count) uygulama dosyasi cikarildi"
    }
    # Yarıda kalmış koruma kopyaları
    if (Test-Path -LiteralPath $script:VaultFolder) {
        Get-ChildItem -LiteralPath $script:VaultFolder -Filter '*.tmp' -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    }
    # Önceki güncellemeden kalan eski dosyalar
    $old = Join-Path $script:SystemFolder '_old'
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
    # v3.0 sessiz başlatıcısı artık kullanılmıyor
    $oldLauncher = Join-Path $script:SystemFolder 'Launcher.exe'
    if (Test-Path -LiteralPath $oldLauncher) { Remove-Item -LiteralPath $oldLauncher -Force -ErrorAction SilentlyContinue }
    Set-AppAttributes
}

function Get-DesktopTarget {
    return (Join-Path ([Environment]::GetFolderPath('Desktop')) 'short-term-files')
}

function Test-AtDesktopTarget {
    return ($script:BaseFolder.TrimEnd('\') -ieq (Get-DesktopTarget))
}

# Uygulamayı Masaüstü\short-term-files klasörüne kopyalar (ZIP başka bir yere açıldıysa).
# Hedefte zaten bulunan ayar/koruma/log dosyalarının üzerine yazılmaz.
function Copy-AppToDesktop {
    $target = Get-DesktopTarget
    $targetSystem = Join-Path $target '.system'
    New-Item -ItemType Directory -Path $targetSystem -Force | Out-Null
    Copy-Item -LiteralPath $script:AppExe -Destination $target -Force
    foreach ($item in Get-ChildItem -LiteralPath $script:SystemFolder -Force) {
        if ($item.Name -eq '_old') { continue }
        if ($script:DataFiles -contains $item.Name -and (Test-Path -LiteralPath (Join-Path $targetSystem $item.Name))) { continue }
        Copy-Item -LiteralPath $item.FullName -Destination $targetSystem -Recurse -Force
    }
    Get-ChildItem -LiteralPath $target -Recurse -Force -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -like "$targetSystem*" -or $_.Name -eq $script:AppExeName } |
        Unblock-File -ErrorAction SilentlyContinue
    Write-Log "Uygulama masaustune kopyalandi: $target"
    return $target
}
#endregion

#region Otomatik başlatma (Görev Zamanlayıcı)
function Get-TaskInfo {
    $task = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
    if (-not $task) { return $null }
    $info = $task | Get-ScheduledTaskInfo -ErrorAction SilentlyContinue
    $exe = [string]$task.Actions[0].Execute
    $cmd = "$exe $([string]$task.Actions[0].Arguments)"
    [pscustomobject]@{
        State       = [string]$task.State
        LastRun     = $(if ($info -and $info.LastRunTime -and $info.LastRunTime.Year -gt 2000) { $info.LastRunTime } else { $null })
        IsCurrent   = ($exe.Trim('"') -ieq $script:AppExe)
        # Görev bu kurulum klasöründeki (eski) bir dosyayı mı çalıştırıyor?
        BelongsHere = ($cmd.IndexOf($script:BaseFolder.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) -ge 0)
    }
}

# Oturum açılışı görevini oluşturur/günceller: "Dosya Temizleyici.exe /startup".
# -AllowElevation: eski görev yönetici olarak oluşturulmuşsa UAC onayı istenmesine izin verir.
function Install-CleanupTask {
    param([switch]$AllowElevation)
    if (-not (Test-Path -LiteralPath $script:ConfigFile)) { Save-Config ([pscustomobject]@{}) }
    if (-not (Test-Path -LiteralPath $script:ProtectedFile)) { Save-ProtectedEntries @() }
    if (-not (Test-Path -LiteralPath $script:AppExe) -and -not (Build-AppExe)) { throw "$script:AppExeName bulunamadi ve derlenemedi" }

    $action = New-ScheduledTaskAction -Execute $script:AppExe -Argument '/startup' -WorkingDirectory $script:BaseFolder
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
    $trigger.Delay = 'PT20S'
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    $register = {
        Register-ScheduledTask -TaskName $script:TaskName -Description 'Kisa Sureli Dosya Temizleyici - oturum acilisinda baslatir' `
            -Action $action -Trigger $trigger -Settings $settings -User $env:USERNAME -RunLevel Limited -Force -ErrorAction Stop | Out-Null
    }

    try { & $register }
    catch {
        # Yönetici olarak oluşturulmuş eski bir görev normal kullanıcı tarafından üzerine yazılamaz:
        # önce kaldırılır, ardından görev kullanıcı adına yeniden oluşturulur.
        if (-not (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue)) { throw }
        Write-Log "Mevcut gorev guncellenemedi ($($_.Exception.Message)), kaldirilip yeniden olusturuluyor"
        Remove-TaskWithFallback -AllowElevation:$AllowElevation
        & $register
    }

    Install-Shortcuts -StartMenu
    Write-Log 'Otomatik baslatma kuruldu'
}

# Görevi kaldırır; erişim reddedilirse ve izin verilmişse tek seferlik yönetici onayı (UAC) ister.
function Remove-TaskWithFallback {
    param([switch]$AllowElevation)
    try {
        Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false -ErrorAction Stop
        return
    }
    catch {
        if (-not $AllowElevation) { throw }
    }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $cmd = "Unregister-ScheduledTask -TaskName '$script:TaskName' -Confirm:`$false"
    $proc = Start-Process -FilePath $ps -Verb RunAs -WindowStyle Hidden -Wait -PassThru `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command $cmd"
    if (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue) {
        throw "Eski gorev kaldirilamadi (cikis kodu: $($proc.ExitCode))"
    }
}

function Uninstall-CleanupTask {
    param([switch]$AllowElevation)
    $removed = $false
    if (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue) {
        Remove-TaskWithFallback -AllowElevation:$AllowElevation
        Write-Log 'Otomatik baslatma kaldirildi'
        $removed = $true
    }
    return $removed
}

# Kurulum sihirbazındaki seçimleri uygular. $Options: 'autostart','desktop','foldericon' içeren dizi.
function Invoke-Setup {
    param([string[]]$Options, [switch]$AllowElevation)
    $errors = New-Object System.Collections.Generic.List[string]
    if ($Options -contains 'autostart') {
        try { Install-CleanupTask -AllowElevation:$AllowElevation } catch { $errors.Add("Otomatik başlatma: $($_.Exception.Message)") }
    }
    Install-Shortcuts -StartMenu -Desktop:($Options -contains 'desktop')
    if ($Options -contains 'foldericon') { [void](Set-FolderIcon) }
    Set-AppAttributes
    Save-Config ([pscustomobject]@{ setupDone = $true })
    Write-Log "Kurulum tamamlandi: $($Options -join ', ')"
    return $errors.ToArray()
}
#endregion

#region Güncelleme (GitHub Releases)
function Enable-Tls12 {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
}

function New-UpdateClient {
    Enable-Tls12
    $wc = New-Object System.Net.WebClient
    $wc.Headers['User-Agent'] = "ShortTermFileCleaner/$script:AppVersion"
    $wc.Encoding = [System.Text.Encoding]::UTF8
    return $wc
}

function ConvertTo-AppVersion {
    param([string]$Text)
    $clean = ([string]$Text).Trim().TrimStart('v', 'V')
    $v = $null
    if ([version]::TryParse($clean, [ref]$v)) { return $v }
    return $null
}

# GitHub "latest release" yanıtını yorumlar.
function Read-ReleaseInfo {
    param([string]$Json)
    $r = $Json | ConvertFrom-Json
    $latest = ConvertTo-AppVersion $r.tag_name
    $current = ConvertTo-AppVersion $script:AppVersion
    [pscustomobject]@{
        Version   = $(if ($latest) { $latest.ToString() } else { [string]$r.tag_name })
        Available = ($latest -and $current -and $latest -gt $current)
        Notes     = [string]$r.body
        ZipUrl    = [string]$r.zipball_url
        PageUrl   = [string]$r.html_url
    }
}

# Eşzamanlı (betik/test için). Arayüz, aynı istekleri dondurmamak için zaman uyumsuz yapar.
function Get-LatestRelease {
    $wc = New-UpdateClient
    try { return Read-ReleaseInfo ($wc.DownloadString($script:UpdateApi)) } finally { $wc.Dispose() }
}

# İndirilen ve açılan sürümün kök klasörünü bulur (GitHub ZIP'i tek bir üst klasör içerir).
function Find-ReleaseRoot {
    param([string]$ExtractedPath)
    $candidates = @($ExtractedPath) + @(Get-ChildItem -LiteralPath $ExtractedPath -Directory -Force | ForEach-Object { $_.FullName })
    foreach ($c in $candidates) {
        if ((Test-Path -LiteralPath (Join-Path $c $script:AppExeName)) -and
            (Test-Path -LiteralPath (Join-Path $c '.system\MainApp.ps1')) -and
            (Test-Path -LiteralPath (Join-Path $c '.system\Core.ps1'))) { return $c }
    }
    return $null
}

# Yeni sürümü yerinde kurar. Kullanıcı verileri (ayarlar, koruma listesi, loglar) korunur.
# Çalışan exe yeniden adlandırılarak .system\_old'a alınır (Windows buna izin verir), bir sonraki açılışta silinir.
# Herhangi bir adım başarısız olursa önceki dosyalar geri yüklenir.
function Install-UpdateFromFolder {
    param([string]$Source)
    $root = Find-ReleaseRoot $Source
    if (-not $root) { throw 'İndirilen paket beklenen dosyaları içermiyor' }
    $coreText = Get-Content -LiteralPath (Join-Path $root '.system\Core.ps1') -Raw -Encoding UTF8
    if ($coreText -notmatch "AppVersion\s*=\s*'([0-9.]+)'") { throw 'Yeni sürüm numarası okunamadı' }
    $newVersion = $Matches[1]

    $stamp = Get-Date -Format 'yyyyMMddHHmmss'
    $old = Join-Path $script:SystemFolder '_old'
    $backup = Join-Path $old "backup-$stamp"
    New-Item -ItemType Directory -Path $backup -Force | Out-Null
    $skip = @($script:DataFiles) + @('_old', 'cleanup-v1.log')

    # Yedek: mevcut sistem dosyaları + exe
    foreach ($item in Get-ChildItem -LiteralPath $script:SystemFolder -Force) {
        if ($skip -contains $item.Name) { continue }
        Copy-Item -LiteralPath $item.FullName -Destination $backup -Recurse -Force
    }
    $movedExe = $null
    try {
        if (Test-Path -LiteralPath $script:AppExe) {
            $movedExe = Join-Path $old "app-$stamp.exe"
            Move-Item -LiteralPath $script:AppExe -Destination $movedExe -Force
        }
        Copy-Item -LiteralPath (Join-Path $root $script:AppExeName) -Destination $script:AppExe -Force
        foreach ($item in Get-ChildItem -LiteralPath (Join-Path $root '.system') -Force) {
            if ($skip -contains $item.Name) { continue }
            Copy-Item -LiteralPath $item.FullName -Destination $script:SystemFolder -Recurse -Force
        }
        Get-ChildItem -LiteralPath $script:SystemFolder -Recurse -Force -File -ErrorAction SilentlyContinue |
            Unblock-File -ErrorAction SilentlyContinue
        Unblock-File -LiteralPath $script:AppExe -ErrorAction SilentlyContinue
    }
    catch {
        $err = $_.Exception.Message
        foreach ($item in Get-ChildItem -LiteralPath $backup -Force) {
            Copy-Item -LiteralPath $item.FullName -Destination $script:SystemFolder -Recurse -Force -ErrorAction SilentlyContinue
        }
        if ($movedExe -and (Test-Path -LiteralPath $movedExe)) {
            if (Test-Path -LiteralPath $script:AppExe) { Remove-Item -LiteralPath $script:AppExe -Force -ErrorAction SilentlyContinue }
            Move-Item -LiteralPath $movedExe -Destination $script:AppExe -Force -ErrorAction SilentlyContinue
        }
        Write-Log "Guncelleme basarisiz, onceki surum geri yuklendi: $err"
        throw "Güncelleme kurulamadı, önceki sürüm geri yüklendi: $err"
    }
    Write-Log "Guncellendi: $script:AppVersion -> $newVersion"
    return $newVersion
}

# İndirilen ZIP'i geçici klasöre açar ve kurar.
function Install-UpdateFromZip {
    param([string]$ZipPath)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("stfc-update-" + [guid]::NewGuid().ToString('N'))
    try {
        [System.IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $tmp)
        return Install-UpdateFromFolder $tmp
    }
    finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $ZipPath -Force -ErrorAction SilentlyContinue
    }
}
#endregion
