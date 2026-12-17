@echo off
setlocal
cd /d "%~dp0" || exit /b 1
powershell.exe -NoProfile -NonInteractive -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "Add-Type -AssemblyName System.IO.Compression.FileSystem;" ^
  "$m = Get-Content -Raw -Encoding UTF8 plugin.json | ConvertFrom-Json;" ^
  "$src = Get-Content -Raw -Encoding UTF8 main.lua;" ^
  "if ($m.kind -ne 'lua' -or $m.main -cne 'main.lua') { throw 'Unexpected plugin entry point' };" ^
  "if ($src -cnotmatch '(?m)^local VERSION=\x22([^\x22]+)\x22' -or $Matches[1] -cne $m.version) { throw 'Version mismatch' };" ^
  "$rules = Get-Content -Encoding UTF8 tlds.txt;" ^
  "if (-not $rules -or ($rules -join ',') -cne ($m.network_allow -join ',')) { throw 'Update network_allow from tlds.txt' };" ^
  "New-Item -ItemType Directory -Force -Path dist | Out-Null;" ^
  "$zipPath = Join-Path $PWD 'dist\jarvis-plugin.zip';" ^
  "$temp = $zipPath + [guid]::NewGuid().ToString() + '.tmp';" ^
  "$zip = [IO.Compression.ZipFile]::Open($temp, 'Create');" ^
  "try { foreach ($file in 'plugin.json','main.lua') { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $PWD $file), $file) } } finally { $zip.Dispose() };" ^
  "Move-Item -LiteralPath $temp -Destination $zipPath -Force"
if errorlevel 1 exit /b 1
echo Built dist\jarvis-plugin.zip
