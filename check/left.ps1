# Папки, которые остались после удаления программы: что предлагаем, «Оставить» и «Убрать в корзину»
. "$PSScriptRoot/lib.ps1"
$un = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; $unexe = 'C:\Проба\FxUn.exe'; New-Item -ItemType Directory -Force 'C:\Проба' | Out-Null
# Деинсталлятор, который убирает только запись о программе, а с «нет» не делает ничего
[IO.File]::WriteAllText("$env:TEMP\fxun.cs", 'static class P { static void Main(string[] a) { if (a.Length == 1) Microsoft.Win32.Registry.CurrentUser.DeleteSubKeyTree(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\" + a[0], false); System.Threading.Thread.Sleep(700); } }')
& "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe "/out:$unexe" "$env:TEMP\fxun.cs" | Out-Null
function App($key, $name, $folder, $more = '') { New-Item "$un\$key" -Force | Out-Null; Set-ItemProperty "$un\$key" DisplayName $name; Set-ItemProperty "$un\$key" Publisher 'Проба ООО'; Set-ItemProperty "$un\$key" UninstallString "`"$unexe`" $key$more"; if ($folder) { Set-ItemProperty "$un\$key" InstallLocation $folder } }
function Fill($d, $mb = 1) { New-Item -ItemType Directory -Force "$d\внутри" | Out-Null; [IO.File]::WriteAllBytes("$d\внутри\данные.bin", [byte[]]::new($mb * 1MB)); $d }
$pf = $env:ProgramFiles; $pd = $env:ProgramData; $ro = $env:APPDATA; $lo = $env:LOCALAPPDATA
$bin = { (New-Object -ComObject Shell.Application).Namespace(10).Items().Count }
function Uninstall($name) {
    Page 'Обзор'; Page 'Программы'; TabTo 'Установленные'; $e = WaitFor 'поле поиска' 10 { All $CT::Edit | select -First 1 }; $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($name); Start-Sleep 1; $old = Texts
    Press (InRow $name $CT::Button 'Удалить'); [void](Answer 'Удалить'); $c = [Diagnostics.Stopwatch]::StartNew()
    WaitFor 'итог удаления' 60 { (InDialog) -or ($c.Elapsed.TotalSeconds -gt 2 -and -not (Busy) -and (Texts | ? { $_ -notin $old -and $_ -like "*$name*" -and $_ -notlike 'Удаляется*' })) } | Out-Null; Start-Sleep -Milliseconds 700
    if (InDialog) { 'ВОПРОС: ' + (Dialog).Text } else { @(Texts | ? { $_ -notin $old }) -join ' // ' }
}
Start-Fortochka
Check '«Оставить»: папки на месте' {
    $d = (Fill "$pf\Фантик Плеер" 3), (Fill "$pd\Фантик Плеер" 2), (Fill "$ro\Проба\Фантик Плеер"), (Fill "$lo\Фантик Плеер"); App 'FxA' 'Фантик Плеер 3.1.4 (x64)' $d[0]
    $q = Uninstall 'Фантик Плеер 3.1.4 (x64)'; Shot 'остались-папки'; foreach ($x in $d) { Must ($q -like "*$x*") "не предложена $x; $q" }; [void](Answer 'Оставить'); Start-Sleep 2; foreach ($x in $d) { Must (Test-Path "$x\внутри\данные.bin") "УДАЛЕНА $x" }; $q
}
Check '«Убрать в корзину»: папки в корзине, соседние целы' {
    $d = (Fill "$pf\Кубик Рисовалка" 3), (Fill "$pd\Кубик Рисовалка" 2); $near = Fill "$pd\Кубик Рисовалка Плюс"; App 'FxB' 'Кубик Рисовалка' $d[0]; App 'FxB2' 'Кубик Рисовалка Плюс' $near; $n = & $bin
    $q = Uninstall 'Кубик Рисовалка'; Must ($q -like "*$($d[1])*") $q; Must ($q -notlike '*Плюс*') "предложена папка другой программы: $q"; [void](Answer 'Убрать в корзину'); $e = WaitFor 'папки убраны' 30 { if (-not (Test-Path $d[0]) -and -not (Test-Path $d[1])) { @(Texts | ? { $_ -like '*корзин*' }) -join ' / ' + ' ' } }
    Must ((& $bin) -eq $n + 2) "в корзине прибавилось $((& $bin) - $n)"; Must (Test-Path "$near\внутри\данные.bin") 'УДАЛЕНА соседняя папка'; "$q; $e"
}
Check 'Занятый файл: говорим честно' {
    $d = (Fill "$pd\Занятая Проба"), (Fill "$lo\Занятая Проба"); App 'FxC' 'Занятая Проба' ''; $h = [IO.File]::Open("$($d[0])\внутри\данные.bin", 'Open', 'Read', 'None')
    try { $q = Uninstall 'Занятая Проба'; $old = Texts; [void](Answer 'Убрать в корзину'); $m = WaitFor 'сообщение' 60 { if (InDialog) { "ВОПРОС: $((Dialog).Text)" } else { Texts | ? { $_ -like 'Убрано папок*' -or $_ -like 'Папки в корзине*' } | select -First 1 } }; Shot 'занятая'; Close-Dialogs } finally { $h.Dispose() }
    Must (Test-Path "$($d[0])\внутри\данные.bin") 'занятый файл пропал'; Must ($m -notlike 'Папки в корзине*') "неправда: $m"; $m
}
Check 'Папку убрали, пока вопрос открыт: программа говорит правду' {
    $d = Fill "$pd\Исчезающая Проба"; App 'FxG' 'Исчезающая Проба' ''; $q = Uninstall 'Исчезающая Проба'; Must (InDialog) "вопроса нет: $q"; Remove-Item $d -Recurse -Force; $old = Texts; $n = & $bin; [void](Answer 'Убрать в корзину'); $m = WaitFor 'сообщение' 60 { if (InDialog) { "ВОПРОС: $((Dialog).Text)" } else { @(Texts | ? { $_ -notin $old -and $_ -notlike 'Убираю*' }) -join ' / ' } }; Close-Dialogs; Must ((& $bin) -eq $n) 'в корзине что-то появилось'; Must ($m -notlike 'Папки в корзине*') "неправда: $m"; $m
}
Check 'Общую папку, чужую папку внутри и ссылку не предлагаем' {
    App 'FxD' 'Общая Проба' $pf; $o = Fill "$pd\Общая Проба"; App 'FxD2' 'Жилец' (Fill "$o\Жилец"); New-Item -ItemType Junction "$lo\Общая Проба" -Target 'C:\Проба' | Out-Null; $q = Uninstall 'Общая Проба'; if (InDialog) { Shot 'лишнее'; Close-Dialogs; throw "предложено: $q" }; Must (Test-Path $unexe) 'пропала папка за ссылкой'; $q
}
Check 'Программа не удалилась: о папках не спрашиваем' { [void](Fill "$pd\Упрямая Проба"); App 'FxE' 'Упрямая Проба' "$pd\Упрямая Проба" ' нет'; $q = Uninstall 'Упрямая Проба'; if (InDialog) { Close-Dialogs; throw "спросила: $q" }; Must (Test-Path "$pd\Упрямая Проба") 'папка пропала'; $q }
Check 'Папок не осталось: только сообщение' { App 'FxF' 'Чистая Проба' "$pf\Чистая Проба"; $q = Uninstall 'Чистая Проба'; if (InDialog) { Close-Dialogs; throw $q }; Must ($q -like '*удалена*') $q; $q }
Check 'История' { (Journal | select -Last 8 | % { "$($_.Title): $($_.Detail)" }) -join '; ' }
Finish
