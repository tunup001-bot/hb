param([switch]$Auto)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$name    = 'HanbamNaneunHanbang'
$addons  = $PSScriptRoot
$target  = Join-Path $addons $name
$data    = Join-Path $env:LOCALAPPDATA 'HanbamUpdate'
$backups = Join-Path $data 'backup'
$skip    = Join-Path $data 'skip.txt'
$task    = 'HanbamAddonUpdate'
New-Item -ItemType Directory -Force $backups | Out-Null

function Get-Ver {
    $toc = Join-Path $target "$name.toc"
    if (-not (Test-Path $toc)) { return $null }
    $m = Select-String -Path $toc -Pattern '^## Version:\s*(\S+)' | Select-Object -First 1
    if ($m) { $m.Matches[0].Groups[1].Value }
}
function Backup-Current {
    $v = Get-Ver
    if (-not $v) { return }
    $dst = Join-Path $backups $v
    if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
    Copy-Item $target $dst -Recurse
}
function Install-From($src) {
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Copy-Item $src $target -Recurse
}
function Update-Addon([bool]$manual) {
    $r = Invoke-RestMethod 'https://api.github.com/repos/tunup001-bot/hb/releases/latest' -Headers @{ 'User-Agent' = 'hb' }
    $new = $r.tag_name.TrimStart('v')
    $cur = Get-Ver
    if ($cur -and ([version]$new -le [version]$cur)) { Write-Host "이미 최신입니다 ($cur)"; return }
    if (-not $manual -and (Test-Path $skip) -and ((Get-Content $skip) -eq $new)) { return }
    $asset = $r.assets | Where-Object name -like '*.zip' | Select-Object -First 1
    $tmp = Join-Path $data 'tmp'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory $tmp | Out-Null
    $zip = Join-Path $tmp $asset.name
    Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath $tmp -Force
    $src = Join-Path $tmp $name
    if (-not (Test-Path (Join-Path $src "$name.toc"))) { throw 'ZIP 안에 애드온이 없습니다' }
    Backup-Current
    Install-From $src
    Remove-Item $skip -ErrorAction SilentlyContinue
    Write-Host "업데이트 완료: $new"
}
function Restore-Addon {
    $list = @(Get-ChildItem $backups -Directory | Sort-Object { [version]$_.Name } -Descending)
    if ($list.Count -eq 0) { Write-Host '백업이 없습니다. 업데이트를 한 번 해야 생깁니다.'; return }
    for ($i = 0; $i -lt $list.Count; $i++) { Write-Host "  $($i + 1). $($list[$i].Name)" }
    $n = (Read-Host '돌아갈 번호') -as [int]
    if ($n -lt 1 -or $n -gt $list.Count) { return }
    $cur = Get-Ver
    $pick = $list[$n - 1]
    Backup-Current
    Install-From $pick.FullName
    if ($cur -and $cur -ne $pick.Name) { Set-Content $skip $cur }
    Write-Host "$($pick.Name) 버전으로 돌아갔습니다. $cur 은(는) 자동 설치하지 않습니다."
}

if ($Auto) { try { Update-Addon $false } catch {}; exit }

while ($true) {
    Write-Host "`n현재 버전: $(Get-Ver)"
    Write-Host '1. 지금 업데이트   2. 이전 버전으로 롤백'
    Write-Host '3. 자동 업데이트 켜기   4. 자동 업데이트 끄기   0. 종료'
    try {
        switch (Read-Host '번호') {
            '1' { Update-Addon $true }
            '2' { Restore-Addon }
            '3' {
                $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Auto"
                $t = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 30) -RepetitionDuration (New-TimeSpan -Days 3650)
                Register-ScheduledTask -TaskName $task -Action $a -Trigger $t -Force | Out-Null
                Write-Host '30분마다 자동 확인합니다.'
            }
            '4' { Unregister-ScheduledTask -TaskName $task -Confirm:$false; Write-Host '자동 업데이트를 껐습니다.' }
            '0' { exit }
        }
    } catch { Write-Host "오류: $($_.Exception.Message)" }
}
