# Автозагрузка и лишние записи реестра
. "$PSScriptRoot/lib.ps1"
$run = 'Software\Microsoft\Windows\CurrentVersion\Run'; $un = 'Software\Microsoft\Windows\CurrentVersion\Uninstall'
New-Item "HKCU:\$run" -ErrorAction Ignore | Out-Null; Set-ItemProperty "HKCU:\$run" FxUser 'C:\Windows\notepad.exe /x'; Set-ItemProperty "HKLM:\$run" FxAll 'C:\Windows\notepad.exe'
$lnk = [Environment]::GetFolderPath('Startup') + '\Notepad fx.lnk'; New-Item -ItemType Directory -Force (Split-Path $lnk) | Out-Null; $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk); $s.TargetPath = 'C:\Windows\notepad.exe'; $s.Save()
$ap = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
Start-Fortochka; Page 'Автозагрузка'; Shot 'автозагрузка'
foreach ($c in @('FxUser', "HKCU:\$ap\Run", 'FxUser'), @('FxAll', "HKLM:\$ap\Run", 'FxAll'), @('Notepad fx', "HKCU:\$ap\StartupFolder", 'Notepad fx.lnk')) {
    Check "Автозагрузка: $($c[0]) выключается и включается" {
        $st = { (gp $c[1] -ErrorAction Ignore).($c[2])[0] }; Press (Switch-Of $c[0]); Start-Sleep 1; $off = & $st; Press (Switch-Of $c[0]); Start-Sleep 1; $on = & $st
        Must ($off % 2 -eq 1 -and $on % 2 -eq 0) "байт: $off, потом $on"; 'запись StartupApproved как у Диспетчера задач'
    }
}
Start-Fortochka; Page 'Обслуживание'; Expand 'Для опытных'
function Issues { if (InDialog) { Close-Dialogs }; $r = @(); $lb = All $CT::CheckBox; foreach ($x in $lb) { $r += (All $CT::Text $null $x | % { $_.Current.Name }) -join ' :: ' }; $r }
function Snap { $o = [ordered]@{}; foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', "HKCU:\$un", "HKLM:\$run", "HKCU:\$run", 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths') { $i = Get-Item $k -ErrorAction Ignore; if ($i) { foreach ($v in $i.GetValueNames()) { $o["$k|$v"] = 1 }; foreach ($c in $i.GetSubKeyNames()) { $o["$k\$c"] = 1 } } }; $o }
Check 'Чистая машина: что программа считает лишним' { $m = Act { Press (Button 'Проверить реестр') } 180; Shot 'реестр'; $i = Issues; $i | % { Say "  ЛИШНЕЕ $_" }; "$m; строк на экране: $($i.Count)" }
Check 'Запись об удалённой программе удаляется и возвращается из «Истории»' {
    New-Item "HKCU:\$un\FxGhost" -Force | Out-Null; Set-ItemProperty "HKCU:\$un\FxGhost" DisplayName 'Призрак'; Set-ItemProperty "HKCU:\$un\FxGhost" UninstallString 'C:\Program Files\Нет такой\un.exe /S'; Set-ItemProperty "HKCU:\$un\FxGhost" EstimatedSize 77 -Type DWord
    Set-ItemProperty "HKCU:\$run" FxGhost '"C:\Program Files\Нет такой\a.exe" /min'; $a = Snap
    Act { Press (Button 'Проверить реестр') } 180 | Out-Null; Shot 'реестр-призрак'; Press (Button 'Удалить *запис*'); $q = Answer 'Удалить'; $e = Idle 120; Close-Dialogs; $b = Snap
    $gone = @($a.Keys | ? { -not $b.Contains($_) }); $gone | % { Say "  УДАЛЕНО $_" }; Must (-not (Test-Path "HKCU:\$un\FxGhost")) "не удалилось; $q; $e"; Must (Test-Path $lnk) 'пропал ярлык'
    Must ($b.Contains("HKCU:\$run|FxUser") -and $b.Contains("HKLM:\$run|FxAll")) 'УДАЛЕНА рабочая запись автозагрузки'
    Page 'История'; Press (Button 'Вернуть записи*'); [void](Answer 'Вернуть'); $e = Idle 60; if ($e) { throw $e }; $c = Snap; $miss = @($a.Keys | ? { -not $c.Contains($_) }); Must ($miss.Count -eq 0) "не вернулось: $($miss -join '; ')"
    $g = Get-Item "HKCU:\$un\FxGhost"; Must ($g.GetValue('EstimatedSize') -eq 77 -and $g.GetValueKind('EstimatedSize') -eq 'DWord') 'вернулось с другим типом'; "удалено $($gone.Count), вернулось всё"
}
Finish
