@echo off
rem Put this file in Interface\AddOns and double-click it.
set "ADDONS=%~dp0."
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; $r=Invoke-RestMethod 'https://api.github.com/repos/tunup001-bot/hb/releases/latest' -Headers @{'User-Agent'='hb'}; $a=$r.assets | Where-Object name -like '*.zip' | Select-Object -First 1; $z=Join-Path $env:TEMP $a.name; Invoke-WebRequest $a.browser_download_url -OutFile $z -UseBasicParsing; Expand-Archive $z -DestinationPath $env:ADDONS -Force; Write-Host ('Updated to ' + $r.tag_name)"
pause
