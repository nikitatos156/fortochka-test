# «Задания программ»: список против Планировщика Windows, выключение и включение настоящих заданий
. "$PSScriptRoot/lib.ps1"
$np = "$env:windir\notepad.exe"; $day = New-ScheduledTaskTrigger -Daily -At 4am; $act = New-ScheduledTaskAction -Execute $np
function Reg($path, $name, $a, $tr, $set) { $p = @{ TaskPath = $path; TaskName = $name; Action = $a; Force = $true }; if ($tr) { $p.Trigger = $tr }; if ($set) { $p.Settings = $set }; Register-ScheduledTask @p | Out-Null }
Reg '\' 'FxВход' (New-ScheduledTaskAction -Execute "`"$np`"" -Argument '/x "a b"') (New-ScheduledTaskTrigger -AtLogOn)
Reg '\FxФирма\Глубже\' 'FxДень' $act $day
Reg '\' 'FxСкрытое' $act (New-ScheduledTaskTrigger -AtStartup) (New-ScheduledTaskSettingsSet -Hidden)
Reg '\' 'FxНет программы' (New-ScheduledTaskAction -Execute 'C:\нет такой\a.exe') $day
Reg '\' 'FxПеременная' (New-ScheduledTaskAction -Execute '%windir%\System32\cmd.exe') $null
Reg '\' 'FxВыключено' $act $day; Disable-ScheduledTask -TaskName 'FxВыключено' | Out-Null
Reg '\Microsoft\FxСистема\' 'FxЧужое' $act $day
$theirs = { @(Get-ScheduledTask | ? { $_.TaskPath -notlike '\Microsoft\*' -and $_.TaskPath -notlike '\Fortochka\*' }) }
function State($n) { "$((Get-ScheduledTask -TaskName $n).State)" }
function Detail($n) { $t = Texts; $t[[array]::LastIndexOf($t, $n) + 1] }
Start-Fortochka; Page 'Автозагрузка'; Start-Sleep 1; Shot 'задания'; $t = Texts; Say "ТЕКСТ :: $($t -join ' / ')"
Check 'Список совпадает с Планировщиком, заданий Windows в нём нет' {
    $s = @(All $null | ? { $p = $null; $_.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$p) } | % { $_.Current.Name }); $w = & $theirs; $no = @($w | ? { $_.TaskName -notin $s } | % { $_.TaskPath + $_.TaskName }); Must ($no.Count -eq 0) "не показаны: $($no -join ', ')"
    $i = [array]::IndexOf($t, 'Задания программ'); $ms = @(Get-ScheduledTask -TaskPath '\Microsoft\*' | % TaskName); $own = @($w | % TaskName); $bad = @($t[($i + 2)..($t.Count)] | ? { $_ -in $ms -and $_ -notin $own }); Must ($bad.Count -eq 0) "показаны задания Windows: $($bad -join ', ')"; "$($w.Count): $(($w | % { $_.TaskPath + $_.TaskName }) -join ', ')"
}
Check 'Когда запускается и чьё' {
    $e = [ordered]@{ 'FxВход' = '*при входе в Windows'; 'FxДень' = '*по расписанию'; 'FxСкрытое' = '*при включении компьютера'; 'FxНет программы' = 'Программа удалена, задание осталось'; 'FxПеременная' = '*запускает сама программа' }
    $r = foreach ($k in $e.Keys) { $d = Detail $k; Must ($d -like $e[$k]) "«$k»: $d"; "${k}: $d" }; $r -join '; '
}
Check 'Выключенное показано выключенным' { Must (-not (IsOn (Switch-Of 'FxВыключено'))) 'показано включённым'; Must (IsOn (Switch-Of 'FxВход')) 'включённое показано выключенным'; 'верно' }
foreach ($n in 'FxВход', 'FxДень', 'FxСкрытое') {
    Check "Выключить и включить «$n»" {
        $x = { $k = Get-ScheduledTask -TaskName $n; (Export-ScheduledTask -TaskPath $k.TaskPath -TaskName $n) -replace '<Enabled>\w+</Enabled>', '' -replace '\s+', '' }; $a = & $x
        Press (Switch-Of $n); Start-Sleep 1; if (InDialog) { throw (Dialog).Text }; WaitFor 'выключение' 15 { (State $n) -eq 'Disabled' } | Out-Null; Must (-not (IsOn (Switch-Of $n))) 'на экране «вкл»'
        Press (Switch-Of $n); Start-Sleep 1; if (InDialog) { throw (Dialog).Text }; WaitFor 'включение' 15 { (State $n) -eq 'Ready' } | Out-Null; Must ((& $x) -eq $a) 'в задании изменилось что-то ещё'; 'Disabled → Ready, остальное в задании прежнее'
    }
}
Check 'Включить то, что было выключено' { Press (Switch-Of 'FxВыключено'); WaitFor 'включение' 15 { (State 'FxВыключено') -eq 'Ready' } | Out-Null; 'Ready' }
Check 'Выбор виден после перезапуска программы' { Press (Switch-Of 'FxДень'); WaitFor 'выключение' 15 { (State 'FxДень') -eq 'Disabled' } | Out-Null; Start-Fortochka; Page 'Автозагрузка'; Must (-not (IsOn (Switch-Of 'FxДень'))) 'показано включённым'; 'выключено' }
Check 'Задание удалили мимо программы: объясняем' {
    Unregister-ScheduledTask -TaskName 'FxВыключено' -Confirm:$false; Press (Switch-Of 'FxВыключено'); $q = (WaitFor 'объяснение' 15 { Dialog }).Text; Close-Dialogs; Must ($q -like '*не поменялось*') $q; Must (IsOn (Switch-Of 'FxВыключено')) 'переключатель не вернулся'; $q
}
Check 'F5 перечитывает список' { Key 0x74; WaitFor 'задание исчезло' 20 { -not (Texts | ? { $_ -eq 'FxВыключено' }) } | Out-Null; Must (Texts | ? { $_ -eq 'FxВход' }) 'пропали и остальные'; 'исчезло' }
Check 'Своё расписание «Форточки» здесь не показано' { Page 'Обслуживание'; Press (Switch-Of 'Очищать каждое воскресенье'); WaitFor 'расписание' 60 { Get-ScheduledTask -TaskPath '\Fortochka\' -ErrorAction Ignore } | Out-Null; $o = @(Get-ScheduledTask -TaskPath '\Fortochka\' | % TaskName); Start-Sleep 1; Page 'Автозагрузка'; Must (-not (Texts | ? { $_ -in $o })) 'показано'; "$o" }
Check 'Служба Планировщика и журнал' { $j = @(Journal | ? { $_.Title -like 'Задание*' }); Must ($j.Count -ge 8) "записей $($j.Count)"; ($j | select -First 3 | % { "$($_.Title): $($_.Detail)" }) -join '; ' }
Finish
