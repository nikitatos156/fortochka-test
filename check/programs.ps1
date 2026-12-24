# Программы: удаление настоящими деинсталляторами трёх видов, обновление через winget, встроенные приложения
. "$PSScriptRoot/lib.ps1"
$keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
function Installed { Get-ItemProperty $keys -ErrorAction Ignore | ? { $_.DisplayName -and $_.UninstallString } }
$yes = 'Yes', 'Finish', 'Close', 'Uninstall', 'Next >', 'Next', 'OK'
function Kind($p) { if ($p.UninstallString -match 'msiexec') { 'MSI' } elseif ($p.UninstallString -match 'unins\d+\.exe') { 'Inno Setup' } else { 'NSIS или свой' } }
function Search($t) { $e = WaitFor 'поле поиска' 10 { All $CT::Edit | select -First 1 }; $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($t); Start-Sleep 1 }
function Remove-Program($p, [string[]]$press, [switch]$stay) {
    $name = $p.DisplayName.Trim(); Page 'Обзор'; Page 'Программы'; Search $name; $old = Texts; $before = [Fx.Win]::Tops() | % { ($_ -split "`t")[0] }
    Press (InRow $name $CT::Button 'Удалить'); [void](Answer 'Удалить'); $log = Drive-Uninstaller $press $before
    $m = @(Texts | ? { $_ -notin $old }) -join ' // '; if (InDialog) { $m = (Dialog).Text; Close-Dialogs }
    $left = Installed | ? { $_.DisplayName.Trim() -eq $name }
    if ($stay) { Must $left 'программа удалилась после отказа' } else { Must (-not $left) "осталась в списке Windows; $m; нажато: $log" }
    "$(Kind $p); $m; нажато: $log"
}
Start-Fortochka
Check 'Список совпадает с Windows' { Page 'Программы'; Shot 'программы'; $n = [int](((Texts | ? { $_ -match '^\d+\sпрограмм' }) -split '\s')[0]); $w = @(Installed | ? { $_.SystemComponent -ne 1 -and -not $_.ParentKeyName } | select DisplayName, DisplayVersion -Unique).Count; Must ([math]::Abs($n - $w) -le 1) "в программе $n, в Windows $w"; "$n" }
Say "Можно удалять: $((Installed | % { "$($_.DisplayName) [$(Kind $_)]" }) -join ' | ')"
$cli = Installed | ? DisplayName -like 'GitHub CLI*' | select -First 1
Check 'Отказаться в деинсталляторе (MSI)' { if (-not $cli) { Skip 'нет подходящей программы' }; Remove-Program $cli 'No' -stay }
Check 'Удалить программу MSI' { if (-not $cli) { Skip 'нет подходящей программы' }; Remove-Program $cli $yes }
Check 'Удалить программу со своим деинсталлятором (7-Zip)' { $p = Installed | ? DisplayName -like '7-Zip*' | select -First 1; if (-not $p) { Skip 'нет' }; Remove-Program $p $yes }
Check 'Удалить программу NSIS' { $p = Installed | ? DisplayName -match '^(Mozilla Firefox|Notepad\+\+|Unity Hub)' | select -First 1; if (-not $p) { Skip 'на машине нет программы с NSIS' }; Remove-Program $p $yes }
Check 'Удалить программу Inno Setup' { $p = Installed | ? DisplayName -match '^(ImageMagick|OpenSSL)' | select -First 1; if (-not $p) { Skip 'нет' }; Remove-Program $p $yes }
Check 'Деинсталлятора нет на диске' {
    $k = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\FxGhost'; New-Item $k -Force | Out-Null; Set-ItemProperty $k DisplayName 'Призрак'; Set-ItemProperty $k UninstallString 'C:\Program Files\Нет такой\un.exe'
    Page 'Обзор'; Page 'Программы'; Search 'Призрак'; Press (InRow 'Призрак' $CT::Button 'Удалить'); [void](Answer 'Удалить'); $q = Idle 60; Close-Dialogs; Remove-Item $k; Must ($q -like '*не найден*') "сообщение: $q"; $q
}
Check 'Обновления: поиск через winget' {
    Page 'Программы'; TabTo 'Обновления'; $wg = Get-Command winget -ErrorAction Ignore
    if ($wg) { winget source update --name winget | Out-Null; winget install --id Notepad++.Notepad++ --version 8.6.9 --exact --source winget --silent --disable-interactivity | select -Last 2 | % { Say "  $_" } }
    $m = Act { Press (Button 'Найти обновления') } 300; Shot 'обновления'
    if (-not $wg) { Must ($m -like '*Установщик приложений*') "сообщение: $m"; Skip "winget на этой машине нет; программа объяснила: $m" }
    Must ($m -notlike 'ВОПРОС*') $m; Say "  winget напрямую:"; winget upgrade --source winget --disable-interactivity | select -Last 25 | % { Say "  $_" }; $m.Substring(0, [math]::Min(500, $m.Length))
}
Check 'Обновления: обновить одну программу' {
    if (-not (Get-Command winget -ErrorAction Ignore)) { Skip 'нет winget' }
    $v = { (Installed | ? DisplayName -like 'Notepad++*' | select -First 1).DisplayVersion }; $a = & $v; Must $a 'Notepad++ не поставился'
    Press (InRow 'Notepad++*' $CT::Button 'Обновить'); $q = Idle 400; Shot 'обновлено'; Close-Dialogs; $b = & $v; Must ($a -ne $b) "версия не изменилась: $a; $q"; "$a → $b; $((Texts)[-1])"
}
Check 'Встроенные приложения' {
    TabTo 'Встроенные в Windows'; $m = Act { Press (Button 'Показать приложения') } 180; Shot 'встроенные'
    $q = { powershell.exe -NoProfile -Command '(Get-AppxPackage Microsoft.BingWeather).PackageFullName' }; if (-not (& $q)) { Skip "на серверной Windows удалять нечего; программа: $m" }
    Press (InRow 'Погода' $CT::Button 'Удалить'); [void](Answer 'Удалить'); $e = Idle 180; if ($e) { throw $e }; Must (-not (& $q)) 'пакет остался'; "$m; Погода удалена"
}
Check 'История' { (Journal | % { "$($_.Title): $($_.Detail)" }) -join '; ' }
Finish
