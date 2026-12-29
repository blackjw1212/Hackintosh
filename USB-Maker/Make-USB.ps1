# 製作 Hackintosh OpenCore 隨身碟，可選擇一個或多個 macOS 版本。
# 只接受 USB 磁碟，並要求輸入 ERASE <磁碟編號> 才會清除。
param([switch]$LibraryOnly)
$ErrorActionPreference = 'Stop'
# EFI 直接取自 repo 根目錄的 BOOT 和 OC，不另存一份
$RepoRoot = Split-Path -Parent $PSScriptRoot
$MinSize = 4GB
$MaxSize = 256GB
$EfiSize = 1GB
$MacSize = 1536MB
# 只列出 iMac19,1 + RX 6650 XT 可用的版本。
# macOS 11 以前不支援這張顯示卡；macOS 26 不支援 iMac19,1。
$MacVersions = @(
    [pscustomobject]@{ Key = '1'; Name = 'macOS Monterey 12'; Label = 'MONTEREY'; Board = 'Mac-E43C1C25D4880AD6'; Note = '這台以前實際跑過 12.7.3' }
    [pscustomobject]@{ Key = '2'; Name = 'macOS Ventura 13';  Label = 'VENTURA';  Board = 'Mac-4B682C642B45593E'; Note = '建議，這份 EFI 的目標版本' }
    [pscustomobject]@{ Key = '3'; Name = 'macOS Sonoma 14';   Label = 'SONOMA';   Board = 'Mac-827FAC58A8FDFA22'; Note = '內建 Wi-Fi 卡不能用，要另外修補' }
    [pscustomobject]@{ Key = '4'; Name = 'macOS Sequoia 15';  Label = 'SEQUOIA';  Board = 'Mac-7BA5B2D9E42DDD94'; Note = '內建 Wi-Fi 卡不能用，要另外修補' }
)

function Get-UsbCandidate {
    Get-Disk | Where-Object {
        $_.BusType -eq 'USB' -and -not $_.IsBoot -and -not $_.IsSystem -and
        $_.Size -ge $MinSize -and $_.Size -le $MaxSize
    }
}

function Copy-Verified([string]$Source, [string]$Destination) {
    $src = (Resolve-Path -LiteralPath $Source).Path.TrimEnd('\', '/')
    $count = 0
    foreach ($f in Get-ChildItem -LiteralPath $src -Recurse -File -Force) {
        $target = Join-Path $Destination $f.FullName.Substring($src.Length + 1)
        $dir = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $f.FullName -Destination $target -Force
        $a = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
        $b = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
        if ($a -ne $b) { throw "檔案校驗失敗：$target" }
        $count++
    }
    return $count
}

# 從舊的 Config.plist 帶入序號四欄；任何一欄缺少就不修改。
function Copy-Identity([string]$OldConfig, [string]$NewConfig) {
    $old = [IO.File]::ReadAllText($OldConfig)
    $new = [IO.File]::ReadAllText($NewConfig)
    foreach ($k in 'MLB', 'SystemSerialNumber', 'SystemUUID', 'ROM') {
        $type = 'string'
        if ($k -eq 'ROM') { $type = 'data' }
        $rx = [regex]"(<key>$k</key>\s*<$type>)([^<]*)(</$type>)"
        $m = $rx.Match($old)
        if (-not $m.Success -or -not $m.Groups[2].Value.Trim()) { throw "舊設定檔缺少 $k" }
        if ($rx.Matches($new).Count -ne 1) { throw "新設定檔的 $k 欄位數量不對" }
        $value = $m.Groups[2].Value.Trim()
        $t = $rx.Match($new)
        $new = $new.Substring(0, $t.Groups[2].Index) + $value + $new.Substring($t.Groups[2].Index + $t.Groups[2].Length)
    }
    $x = New-Object System.Xml.XmlDocument
    $x.XmlResolver = $null
    $x.LoadXml($new)
    [IO.File]::WriteAllText($NewConfig, $new, (New-Object System.Text.UTF8Encoding($false)))
}

function New-FatPartition([int]$Number, [uint64]$Size, [string]$Label) {
    $p = New-Partition -DiskNumber $Number -Size $Size -AssignDriveLetter
    Format-Volume -Partition $p -FileSystem FAT32 -NewFileSystemLabel $Label -Confirm:$false | Out-Null
    $letter = (Get-Partition -DiskNumber $Number -PartitionNumber $p.PartitionNumber).DriveLetter
    if (-not $letter) { throw "$Label 沒有取得磁碟機代號" }
    return "${letter}:\"
}

# 解析版本輸入，例如 "2"、"1,2"、"A"；有任何無效項目就回傳空陣列。
function Select-MacVersion([string]$Text) {
    $s = $Text.Trim()
    if (-not $s) { $s = '2' }
    if ($s -eq 'a') { return $MacVersions }
    $keys = @($s -split '[,\s、，]+' | Where-Object { $_ } | Select-Object -Unique)
    foreach ($k in $keys) { if ($MacVersions.Key -notcontains $k) { return @() } }
    return @($MacVersions | Where-Object { $keys -contains $_.Key })
}

# 下載到工具資料夾並保留，重做時雜湊相符就不再下載。
function Get-Recovery($Version) {
    $dir = Join-Path (Join-Path $PSScriptRoot 'downloads') $Version.Label
    $image = Join-Path $dir 'BaseSystem.dmg'
    $mark = "$dir.sha256"
    if ((Test-Path -LiteralPath $image) -and (Test-Path -LiteralPath $mark)) {
        if ((Get-FileHash -LiteralPath $image -Algorithm SHA256).Hash -eq [IO.File]::ReadAllText($mark).Trim()) {
            Write-Host "$($Version.Name)：使用先前下載的映像。"
            return $dir
        }
    }
    $py = $null
    foreach ($c in 'py', 'python') { if (Get-Command $c -ErrorAction SilentlyContinue) { $py = $c; break } }
    if (-not $py) { throw '找不到 Python，請先安裝 Python 3' }
    foreach ($old in $dir, $mark) { if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force } }
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Write-Host "`n下載 $($Version.Name)..." -ForegroundColor Cyan
    & $py (Join-Path $PSScriptRoot 'macrecovery/macrecovery.py') -b $Version.Board -m 00000000000000000 -n BaseSystem -o $dir download | Out-Host
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $image)) { throw "$($Version.Name) 下載失敗" }
    [IO.File]::WriteAllText($mark, (Get-FileHash -LiteralPath $image -Algorithm SHA256).Hash)
    return $dir
}

function Invoke-Main {
    foreach ($f in 'BOOT/BOOTx64.efi', 'OC/OpenCore.efi', 'OC/Config.plist') {
        if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot $f))) { throw "缺少 $f，請下載並解壓縮整個 repo 再執行" }
    }
    $disks = @(Get-UsbCandidate)
    if ($disks.Count -eq 0) { throw '找不到 4 GB 到 256 GB 的 USB 隨身碟，請插上後重新執行' }

    Write-Host "`n偵測到的 USB 磁碟："
    foreach ($d in $disks) {
        Write-Host ("  [{0}] {1}  {2:N1} GB" -f $d.Number, $d.FriendlyName, ($d.Size / 1GB)) -ForegroundColor Cyan
        foreach ($p in @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | Where-Object DriveLetter)) {
            $names = (Get-ChildItem -LiteralPath "$($p.DriveLetter):\" -ErrorAction SilentlyContinue | Select-Object -First 8 -ExpandProperty Name) -join ', '
            Write-Host "       $($p.DriveLetter):  內容：$names"
        }
    }
    Write-Host "`n選定的隨身碟會「整支清空」，無法復原。" -ForegroundColor Yellow
    $answer = (Read-Host '確定要清空，請輸入 ERASE 加磁碟編號，例如 ERASE 2').Trim()
    $target = $disks | Where-Object { $answer -ceq "ERASE $($_.Number)" }
    if (-not $target) { Write-Host '輸入不符，已取消，沒有更動任何磁碟。'; return }

    Write-Host "`n要放哪些 macOS 版本："
    foreach ($v in $MacVersions) { Write-Host ("  {0}. {1}  ({2})" -f $v.Key, $v.Name, $v.Note) }
    $picked = @()
    while ($picked.Count -eq 0) {
        $picked = @(Select-MacVersion (Read-Host '輸入編號，多個用逗號隔開，A 為全部，直接按 Enter 為 2'))
        if ($picked.Count -eq 0) { Write-Host '編號無效，請重新輸入。' -ForegroundColor Yellow }
    }
    $need = $EfiSize + $picked.Count * $MacSize + 64MB
    if ($target.Size -lt $need) { throw ('隨身碟太小，這些版本需要 {0:N1} GB' -f ($need / 1GB)) }

    $oldConfig = (Read-Host '舊的 Config.plist 路徑，用來帶入你的序號（沒有就直接按 Enter）').Trim().Trim('"')
    $identity = $null
    if ($oldConfig) {
        # 在清空前先處理，舊檔就算放在同一支隨身碟也不會遺失
        $identity = Join-Path ([IO.Path]::GetTempPath()) ('cfg_' + [guid]::NewGuid().ToString('N') + '.plist')
        Copy-Item -LiteralPath (Join-Path $RepoRoot 'OC/Config.plist') -Destination $identity
        try { Copy-Identity $oldConfig $identity } catch { Remove-Item -LiteralPath $identity -Force; throw }
    }
    try {
        # 先下載完成才清空隨身碟，下載失敗時隨身碟維持原狀
        $images = @{}
        foreach ($v in $picked) { $images[$v.Label] = @(Get-Recovery $v)[-1] }

        # 清除前重新確認是同一顆磁碟
        $n = [int]$target.Number
        $now = Get-UsbCandidate | Where-Object { $_.Number -eq $n -and $_.UniqueId -eq $target.UniqueId -and $_.Size -eq $target.Size }
        if (-not $now) { throw '磁碟在確認後有變動，已停止' }

        Write-Host '清除並建立分割區...'
        if ($now.PartitionStyle -ne 'RAW') { Clear-Disk -Number $n -RemoveData -RemoveOEM -Confirm:$false }
        if ((Get-Disk -Number $n).PartitionStyle -eq 'RAW') { Initialize-Disk -Number $n -PartitionStyle GPT }
        $oc = New-FatPartition $n $EfiSize 'OPENCORE'

        Write-Host '複製並校驗檔案...'
        $count = 0
        foreach ($d in 'BOOT', 'OC') { $count += Copy-Verified (Join-Path $RepoRoot $d) (Join-Path $oc "EFI/$d") }
        if ($identity) { Copy-Item -LiteralPath $identity -Destination (Join-Path $oc 'EFI/OC/Config.plist') -Force }
        foreach ($v in $picked) {
            Write-Host "寫入 $($v.Name)..."
            $part = New-FatPartition $n $MacSize $v.Label
            $boot = Join-Path $part 'com.apple.recovery.boot'
            $count += Copy-Verified $images[$v.Label] $boot
            # OpenCore 選單顯示的名稱
            [IO.File]::WriteAllText((Join-Path $boot '.contentDetails'), "Install $($v.Name)")
        }
        Write-Host "已寫入並校驗 $count 個檔案。" -ForegroundColor Green
    } finally { if ($identity) { Remove-Item -LiteralPath $identity -Force -ErrorAction SilentlyContinue } }

    Write-Host "`n完成。請先「安全移除硬體」再拔。" -ForegroundColor Green
    Write-Host '重開機按 F8，選這支隨身碟的 UEFI 項目，進 OpenCore 後選要安裝的 macOS 版本。'
    if (-not $oldConfig) { Write-Host '注意：序號四欄是空白的，登入 iCloud 前要先填。' -ForegroundColor Yellow }
}

if (-not $LibraryOnly) {
    try { Invoke-Main } catch { Write-Host "`n已停止：$($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}
