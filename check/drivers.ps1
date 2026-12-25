# Драйверы: список, копия, поиск в Центре обновления Windows
. "$PSScriptRoot/lib.ps1"
Start-Fortochka; Page 'Драйверы'; Shot 'драйверы'; Expand 'Установленные драйверы*'
Check 'Список совпадает с Windows' { $w = @(Get-CimInstance Win32_PnPSignedDriver | ? { $_.DeviceName -and $_.DriverProviderName -and $_.DriverProviderName -ne 'Microsoft' } | % DeviceName | select -Unique); $t = Texts; $miss = @($w | ? { $_ -notin $t }); Must ($miss.Count -eq 0 -or $w.Count -gt 6) "не показаны: $($miss -join '; ')"; "в Windows сторонних: $($w -join ', ')" }
Check 'Проблемные устройства' { $w = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode<>0' | ? ConfigManagerErrorCode -notin 22, 45 | % { "$($_.Name) код $($_.ConfigManagerErrorCode)" }); "Windows: $($w -join '; ')" }
Check 'Сохранить копию драйверов' {
    $d = 'C:\Копия драйверов'; New-Item -ItemType Directory -Force $d | Out-Null; Press (Button 'Сохранить копию'); Pick-Folder $d; $m = Act { } 300; Close-Dialogs
    $inf = @(Get-ChildItem $d -Recurse -Filter *.inf).Count; $n = @(pnputil /enum-drivers | Select-String 'oem\d+\.inf').Count; Must ($inf -ge $n -and $n -gt 0) "сохранено $inf, в Windows $n; $m"; "сохранено $inf из $n; $m"
}
Check 'Поиск, когда Центр обновления отключён политикой' { $m = Act { Press (Button 'Найти драйверы') } 400; Shot 'поиск-политика'; $m }
Check 'Поиск драйверов' {
    # Образ GitHub отключает Центр обновления; для проверки возвращаем как дома (машина одноразовая)
    Remove-Item HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate -Recurse -Force; Set-Service wuauserv -StartupType Manual; Restart-Service wuauserv -Force; Start-Fortochka; Page 'Драйверы'
    $m = Act { Press (Button 'Найти драйверы') } 900; Shot 'поиск'; Must ($m -notlike 'ВОПРОС*') $m; Must $m 'нет ответа'; $m
}
Check 'Установить найденный драйвер' {
    $b = All $CT::Button | ? { $_.Current.Name -like 'Установить драйвер:*' } | select -First 1; if (-not $b) { Skip 'для виртуальной машины новых драйверов нет, установка не проверена' }
    if (-not (Get-CimClass -Namespace root/default -ClassName SystemRestore -ErrorAction Ignore)) { Say 'точек восстановления здесь нет' }
    Press $b; $log = @(Answer 'Установить'); $e = Idle 600
    while ($e) { $log += $e; $btn = (Dialog).Buttons; if ('Принимаю условия' -in $btn) { [void](Answer 'Не устанавливать'); Skip "нужны условия издателя, их принимает только человек: $($e.Substring(0,[math]::Min(200,$e.Length)))" }; if ('Установить без точки' -in $btn) { [void](Answer 'Установить без точки') } else { Close-Dialogs }; $e = Idle 900 }
    Shot 'установка'; ($log + (Texts)[-1]) -join ' >> '
}
Check 'Вернуть драйверы из копии' {
    $d = Get-ChildItem 'C:\Копия драйверов' -Directory | select -First 1; Must $d 'копии нет'; Start-Fortochka; Page 'Драйверы'; $n = @(pnputil /enum-drivers | Select-String 'oem\d+\.inf').Count
    Press (Button 'Вернуть из копии'); Pick-Folder $d.FullName; $log = @(Answer 'Вернуть драйверы'); $e = Idle 300; $log += $e
    if ($e -and 'Установить без точки' -in (Dialog).Buttons) { [void](Answer 'Установить без точки'); $e = Idle 600; $log += $e }
    Shot 'возврат-драйверов'; Close-Dialogs; $n2 = @(pnputil /enum-drivers | Select-String 'oem\d+\.inf').Count; $bad = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode<>0' | ? ConfigManagerErrorCode -notin 22, 45).Count
    Must ($e) 'нет итога'; Must ($n2 -ge $n) "драйверов стало меньше: $n, $n2"; "драйверов $n, стало $n2; проблемных устройств $bad; $($log -join ' >> ')"
}
Finish
