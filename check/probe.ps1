# Разбор: что именно отвечает Windows при создании точки восстановления
[Console]::OutputEncoding = [Text.Encoding]::UTF8
@'
$k='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
Enable-ComputerRestore -Drive C:\; Set-ItemProperty $k SystemRestorePointCreationFrequency 0 -Type DWord
function L { (Get-CimInstance -Namespace root/default -ClassName SystemRestore | % { "$($_.SequenceNumber):$($_.Description)" }) -join ',' }
foreach ($n in 1,2) {
"до [$(L)]"; $t=[Diagnostics.Stopwatch]::StartNew()
$r=([wmiclass]'root/default:SystemRestore').CreateRestorePoint("probe$n",12,100); "ReturnValue=$($r.ReturnValue) за $($t.ElapsedMilliseconds) мс"
foreach ($i in 0..20) { "+$($t.ElapsedMilliseconds) [$(L)]"; if ((L) -match "probe$n") { break }; Start-Sleep 1 } }
vssadmin list shadowstorage
'@ | Set-Content -Encoding utf8BOM "$env:TEMP\p.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\p.ps1"
