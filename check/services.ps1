# Настройки Windows: каждый переключатель включается, меняет то, что обещает, и после перезапуска программы возвращает всё как было
. "$PSScriptRoot/lib.ps1"
$services = 'DiagTrack', 'MapsBroker', 'RetailDemo', 'RemoteRegistry', 'Fax', 'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc', 'XboxGipSvc', 'Spooler'
# На домашней Windows телеметрия и карты включены, а образ GitHub их выключает: ставим как дома
sc.exe config DiagTrack start= auto | Out-Null; sc.exe start DiagTrack | Out-Null
sc.exe config MapsBroker start= delayed-auto | Out-Null
# План «Высокая производительность» на образе уже включён: ставим обычный
powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
Start-Sleep 3
function Snap {
    $s = [ordered]@{}; foreach ($n in $services) { $s["служба $n"] = Svc $n }
    $s['план питания'] = [regex]::Match((powercfg /getactivescheme), '[0-9a-f-]{36}').Value
    $s['гибернация'] = "$((gp HKLM:\SYSTEM\CurrentControlSet\Control\Power).HibernateEnabled)"
    foreach ($k in 'HKCU:\System\GameConfigStore', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize', 'HKLM:\SOFTWARE\Policies\Microsoft\Edge',
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'HKCU:\Control Panel\Desktop\WindowMetrics', 'HKCU:\Control Panel\Desktop',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy', 'HKCU:\Software\Policies\Microsoft\Windows\Explorer', 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh', 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement',
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings', 'HKCU:\Control Panel\Mouse', 'HKCU:\Control Panel\Accessibility\StickyKeys') {
        $r = Get-Item $k -ErrorAction Ignore
        if ($r) { foreach ($v in $r.GetValueNames()) { $x = $r.GetValue($v, $null, 'DoNotExpandEnvironmentNames'); $s["$k\$v"] = "$($r.GetValueKind($v)) " + ($x -join ',') } }
    }
    $s
}
function Changes($a, $b) { @(@($a.Keys) + @($b.Keys) | % { [string]$_ } | sort -Unique | ? { $a[$_] -ne $b[$_] } | % { "$($_ -replace '^HK(CU|LM):.*\\(?=[^\\]+\\[^\\]*$)','…\'): $(if ($null -eq $a[$_]) {'нет'} else {$a[$_]}) → $(if ($null -eq $b[$_]) {'нет'} else {$b[$_]})" }) }

Start-Fortochka; Page 'Настройки Windows'; Shot 'настройки-до'
$titles = @(All $null | ? { $p = $null; $_.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$p) } | % { $_.Current.Name } | ? { $_ })
Say "Переключатели: $($titles -join ' | ')"
$before = Snap; $before.GetEnumerator() | ? Key -match 'служба|план|гибер' | % { Say "  $($_.Key): $($_.Value)" }
$was = @{}; $changed = @{}
foreach ($t in $titles) {
    $sw = Switch-Of $t; $was[$t] = IsOn $sw
    if ($was[$t]) { Say "уже включено: $t"; continue }
    Check "Включить «$t»" {
        $a = Snap; Press $sw; Start-Sleep -Milliseconds 700
        WaitFor 'переключение' 60 { (InDialog) -or (Switch-Of $t).Current.IsEnabled } | Out-Null
        if (InDialog) { $d = (Dialog).Text; Close-Dialogs; Must (-not (IsOn (Switch-Of $t))) "ошибка, но переключатель остался включён: $d"; $x = Changes $a (Snap); Must ($x.Count -eq 0) "отказ, но изменилось: $($x -join '; ')"; Skip "Windows отказала, программа честно сказала: $d" }
        Must (IsOn (Switch-Of $t)) 'переключатель не включился'
        $d = Changes $a (Snap); Must ($d.Count -gt 0) 'переключатель включён, а в Windows ничего не изменилось'
        $changed[$t] = 1; $d -join '; '
    }
}
Shot 'настройки-включены'
Check 'Выбор помнится после перезапуска программы' { Start-Fortochka; Page 'Настройки Windows'; $bad = @($changed.Keys | ? { -not (IsOn (Switch-Of $_)) }); Must ($bad.Count -eq 0) "выключились: $($bad -join ', ')"; "$($changed.Count) включены" }
foreach ($t in @($changed.Keys)) {
    Check "Вернуть «$t»" {
        $a = Snap; Press (Switch-Of $t); Start-Sleep -Milliseconds 700
        WaitFor 'переключение' 60 { (InDialog) -or (Switch-Of $t).Current.IsEnabled } | Out-Null
        if (InDialog) { $d = (Dialog).Text; Close-Dialogs; throw $d }
        Must (-not (IsOn (Switch-Of $t))) 'не выключился'
        (Changes $a (Snap)) -join '; '
    }
}
# Удалённый реестр Windows сама останавливает без дела и запускает снова: сравниваем только режим запуска
Check 'После возврата всё как до программы' { Start-Sleep 4; $z = Snap; foreach ($q in $before, $z) { $q['служба RemoteRegistry'] = "$($q['служба RemoteRegistry'])" -replace ', .*' }; $d = Changes $before $z; Must ($d.Count -eq 0) ($d -join '; '); 'службы, реестр и питание совпали' }
Check 'Кнопка «Включить советы»' {
    Press (Button 'Включить советы*'); $q = Answer 'Включить'; $e = Idle 90; if ($e) { throw $e }
    $left = @(All $CT::Button | % { $_.Current.Name } | ? { $_ -like 'Включить советы*' }); Must ($left.Count -eq 0) "остались: $left"; Shot 'советы-включены'; "после: DiagTrack $(Svc DiagTrack); MapsBroker $(Svc MapsBroker)"
}
Finish
