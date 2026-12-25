# Точка восстановления. На серверной Windows её нет, там проверяем честность сообщения
. "$PSScriptRoot/lib.ps1"
$ps = { param($c) powershell.exe -NoProfile -Command $c }
$has = [bool](Get-CimClass -Namespace root/default -ClassName SystemRestore -ErrorAction Ignore); $freq = { (gp 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -ErrorAction Ignore).SystemRestorePointCreationFrequency }
Start-Fortochka; Page 'Обслуживание'
if ($has) { & $ps 'Disable-ComputerRestore -Drive C:\' }
Check 'Защита системы выключена: программа это объясняет' {
    if ($has) { $n = & $ps '@(Get-ComputerRestorePoint).Count'; & $ps 'try { Checkpoint-Computer -Description "проба" -ErrorAction Stop; "Windows создала" } catch { $_.Exception.Message }' | % { Say "  напрямую: $_" }; Start-Sleep 5; $n2 = & $ps '@(Get-ComputerRestorePoint).Count'; Say "  точек $n, стало $n2; $((vssadmin list shadowstorage) -join ' ')"; if ([int]$n2 -gt [int]$n) { Skip 'отключить защиту на этой машине не удалось: Windows сама создаёт точку' } }
    $m = Act { Press (InRow 'Точка восстановления' $CT::Button 'Создать') } 180; Must ($m -like '*не создана*') "сообщение: $m"; $m }
Check 'Создать точку восстановления' {
    if (-not $has) { Skip 'в серверной Windows нет восстановления системы' }
    & $ps 'Enable-ComputerRestore -Drive C:\' ; $f0 = & $freq
    $m = Act { Press (InRow 'Точка восстановления' $CT::Button 'Создать') } 300; Shot 'точка'; $l = & $ps '(Get-ComputerRestorePoint | select -Last 1).Description'
    Must ($m -like '*создана*' -and $m -notlike '*не создана*') "сообщение: $m; в Windows: $l"; Must ($l) 'Windows точку не показывает'; Must ((& $freq) -eq $f0) 'не вернулась частота точек'; "$m; Windows видит: $l"
}
Check 'Вторая точка сразу после первой' { if (-not $has) { Skip 'то же' }; $m = Act { Press (InRow 'Точка восстановления' $CT::Button 'Создать') } 300; $n = & $ps '@(Get-ComputerRestorePoint).Count'; Must ([int]$n -ge 2) "точек $n; $m"; "точек $n" }
Finish
