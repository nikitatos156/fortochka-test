# Окно: второй запуск, закрытие крестиком во время работы, очистка по расписанию при работающем окне
. "$PSScriptRoot/lib.ps1"
Add-Type -Namespace Fx -Name Min -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c); [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);'
$fx = New-Probe; $h = { $script:App.MainWindowHandle }
$un = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\FxGhost'; New-Item $un -Force | Out-Null; Set-ItemProperty $un DisplayName 'Призрак'; Set-ItemProperty $un UninstallString "`"$fx`" win=1"
function Long-Work { Page 'Программы'; TabTo 'Установленные'; $e = WaitFor 'поле поиска' 10 { All $CT::Edit | select -First 1 }; $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue('Призрак'); Start-Sleep 1; Press (InRow 'Призрак' $CT::Button 'Удалить'); [void](Answer 'Удалить'); WaitFor 'деинсталлятор' 20 { Get-Process FxLoad -ErrorAction Ignore } }
function End-Work { Get-Process FxLoad -ErrorAction Ignore | Stop-Process -Force }
Start-Fortochka
Check 'Второй запуск показывает уже открытое окно' {
    $id = $script:App.Id; $old = & $h; [void][Fx.Min]::ShowWindow($old, 6); Start-Sleep 1; Must ([Fx.Min]::IsIconic($old)) 'не свернулось'; $p = Start-Process $Exe -PassThru; Must $p.WaitForExit(30000) 'вторая копия не вышла'
    WaitFor 'окно развернулось' 10 { -not [Fx.Min]::IsIconic($old) } | Out-Null; Must (@(Get-Process Fortochka).Count -eq 1) 'две копии'; Must (@([Fx.Win]::Tops() | ? { $_ -like "*`t$id" -and $_ -like '*Форточка*' }).Count -eq 1) "окон: $([Fx.Win]::Tops() -join ' | ')"; "код $($p.ExitCode)"
}
Check 'Крестик без работы закрывает сразу' { Close-Window (& $h); Must $script:App.WaitForExit(8000) 'не закрылась'; "код $($script:App.ExitCode)" }
Check 'Крестик во время проверки, которую можно остановить' {
    Start-Fortochka; Page 'Обслуживание'; Press (InRow 'Проверить системные файлы' $CT::Button 'Запустить'); Start-Sleep 5; Close-Window (& $h); $d = WaitFor 'вопрос' 10 { Dialog }; Must ('Остановить и закрыть' -in $d.Buttons) "кнопки: $($d.Buttons -join ', '); $($d.Text)"; Shot 'крестик-поиск'
    [void](Answer (@($d.Buttons | ? { $_ -like 'Не *' })[0])); Start-Sleep 1; Must (-not $script:App.HasExited) 'закрылась после отказа'; Close-Window (& $h); [void](Answer 'Остановить и закрыть'); Must $script:App.WaitForExit(60000) 'не закрылась'; "$($d.Text); код $($script:App.ExitCode)"
}
Check 'Крестик во время простого подсчёта закрывает сразу' { Start-Fortochka; Page 'Место на диске'; Press (Button 'Посчитать папки: Диск C*'); Start-Sleep 2; Close-Window (& $h); Must $script:App.WaitForExit(15000) 'не закрылась'; "код $($script:App.ExitCode)" }
Check 'Пока идёт работа, --clean ждёт своей очереди' {
    Start-Fortochka; [void](Long-Work); $f = "$env:LOCALAPPDATA\CrashDumps\fxw.dmp"; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; [IO.File]::WriteAllBytes($f, [byte[]]::new(1MB))
    $p = Start-Process $Exe '--clean' -PassThru; Start-Sleep 15; Must (Test-Path $f) 'чистит одновременно с окном'; Must (-not $p.HasExited) 'не дождалась'; End-Work; Must $p.WaitForExit(90000) 'не закончила после освобождения'; Must (-not (Test-Path $f)) 'не очистила'; "очистила после окончания работы, код $($p.ExitCode)"
}
Check 'Крестик, когда открыт чужой деинсталлятор' {
    Idle 30 | Out-Null; Page 'Обзор'; $x = Long-Work; Close-Window (& $h); $d = WaitFor 'вопрос' 10 { Dialog }; Shot 'крестик-деинсталлятор'; Must ('Закрыть' -in $d.Buttons) "кнопки: $($d.Buttons -join ', ')"; [void](Answer 'Закрыть'); Must $script:App.WaitForExit(15000) 'не закрылась'; Must (Get-Process FxLoad -ErrorAction Ignore) 'деинсталлятор закрыт вместе с программой'; End-Work; $d.Text
}
Check 'Компьютер занят другой копией: программа ждёт и объясняет' {
    $f = "$env:LOCALAPPDATA\CrashDumps\fxl.dmp"; [IO.File]::WriteAllBytes($f, [byte[]]::new(3MB)); Start-Fortochka; Page 'Очистка'; $l = [IO.File]::Open("$Data\work.lock", 'OpenOrCreate', 'ReadWrite', 'None'); try { $m = Act { Press (Button 'Очистить*') } 30 } finally { $l.Dispose() }; Must ($m -like '*другая копия*') "сообщение: $m"; $m
}
Check 'Крестик, когда прерывать нельзя' {
    $o = 'C:\Копия fx'; New-Item -ItemType Directory -Force $o | Out-Null; Start-Fortochka; Page 'Драйверы'; Press (Button 'Сохранить копию'); Pick-Folder $o; for ($i = 0; $i -lt 200 -and -not (Busy); $i++) { Start-Sleep -Milliseconds 20 }; $busy = Busy; Say "работа началась: $busy"; Close-Window (& $h); $d = try { WaitFor 'вопрос' 8 { Dialog } } catch { if ($script:App.HasExited) { $c = @(Get-ChildItem $o -Recurse -Filter *.inf).Count; Must ($c -eq @(pnputil /enum-drivers | Select-String 'oem\d+\.inf').Count) "программа закрылась, копия неполная: $c"; Skip "копия ($c) успела закончиться раньше крестика" }; throw }; Shot 'крестик-нельзя'; Must ('Закрыть после окончания' -in $d.Buttons) "кнопки: $($d.Buttons -join ', '); $($d.Text)"
    [void](Answer 'Закрыть после окончания'); Must $script:App.WaitForExit(180000) 'не закрылась сама'; "$($d.Text); сохранено $(@(Get-ChildItem $o -Recurse -Filter *.inf).Count)"
}
Finish
