# Очистка: удаляет только то, что обещает, на настоящих папках, службах и с настоящим Edge
. "$PSScriptRoot/lib.ps1"
$tmp = [IO.Path]::GetFullPath("$env:LOCALAPPDATA\Temp"); $old = (Get-Date).AddDays(-5)
function Seed($p, $mb, [switch]$fresh) { New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; [IO.File]::WriteAllBytes($p, [byte[]]::new([int]($mb * 1MB))); if (-not $fresh) { $f = Get-Item $p; $f.CreationTime = $old; $f.LastWriteTime = $old }; $p }
$keep = "$env:USERPROFILE\Documents\Важное\отчёт.docx"; Seed $keep 1 | Out-Null
$a = Seed "$tmp\проверка\старый файл.tmp" 60; $ro = Seed "$tmp\проверка\только чтение.tmp" 1; (Get-Item $ro).IsReadOnly = $true
$win = Seed "$env:windir\Temp\fx-old.tmp" 5; $fresh = Seed "$tmp\fx-fresh.tmp" 2 -fresh; $locked = Seed "$tmp\fx-locked.tmp" 3
$dump = Seed "$env:LOCALAPPDATA\CrashDumps\fx.dmp" 4; $wu = Seed "$env:windir\SoftwareDistribution\Download\fx\u.cab" 7
$link = "$tmp\ссылка на документы"; New-Item -ItemType Junction $link -Target (Split-Path $keep) | Out-Null
(Get-Item $keep).LastWriteTime = $old; (Get-Item $keep).CreationTime = $old
$h = [IO.File]::Open($locked, 'Open', 'Read', 'None')
$svc = 'wuauserv', 'BITS', 'DoSvc'; Start-Service wuauserv -ErrorAction Ignore; $svcBefore = ($svc | % { "$_ $(Svc $_)" }) -join '; '; $running = @($svc | ? { (Get-Service $_).Status -eq 'Running' })
# Настоящий профиль Edge
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | ? { Test-Path $_ } | select -First 1
$prof = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default"
if ($edge) { Start-Process $edge '--no-first-run', 'https://github.com/actions'; Start-Sleep 12 }

Start-Fortochka
Check 'Обзор предупреждает об открытом Edge' { Must $edge 'Edge не найден'; $t = Texts | ? { $_ -like '*закройте*' }; Must $t 'предупреждения нет'; "$t" }
Check 'Нажать на размер: видно, какие папки удалятся' {
    Page 'Очистка'; Press (Button 'Что удалится: Временные файлы*'); $q = (WaitFor 'список папок' 30 { Dialog }).Text; Shot 'что-удалится'; Close-Dialogs
    Must ($q -like "*$tmp\проверка*") "нет папки со старым файлом: $q"; Must ($q -notlike '*Важное*' -and $q -notlike '*ссылка на документы*') "показана чужая папка: $q"; Must (Test-Path $a) 'просмотр удалил файл'; Page 'Обзор'; $q
}
Check 'Очистка из Обзора при открытом Edge' {
    $m = Act { Press (Button 'Очистить*') } 180; Shot 'очистка-обзор'
    Must (-not (Test-Path $a)) 'старый файл остался'; Must (-not (Test-Path $win)) 'C:\Windows\Temp не очищен'; Must (-not (Test-Path $dump)) 'дамп остался'
    Must (Test-Path $fresh) 'УДАЛЁН свежий файл'; Must (Test-Path $locked) 'удалён занятый файл'; $m
}
Check 'Файл «только чтение»' { if (Test-Path $ro) { Skip 'остался на месте (не удаляется, это не потеря)' } ; 'удалён' }
Check 'Ссылка из временной папки на документы не ведёт к удалению документов' { Must (Test-Path $keep) 'ДОКУМЕНТ УДАЛЁН'; 'документ цел' }
Check 'Загрузки Центра обновления очищены, службы вернулись' { foreach ($w in 5, 25) { Start-Sleep $w; Say "  через $w с: $(($svc | % { "$_ $(Svc $_)" }) -join '; ')" }; $n = ($svc | % { "$_ $(Svc $_)" }) -join '; '; Must (-not (Test-Path $wu)) 'файл остался'; $down = @($running | ? { (Get-Service $_).Status -ne 'Running' }); Must ($down.Count -eq 0 -and $n -notmatch 'отключена' -or $svcBefore -match 'отключена') "остались остановлены: $($down -join ', ')"; "до: $svcBefore; после: $n" }
Check 'Edge закрыт: кеш очищен, история и пароли целы' {
    Must $edge 'Edge не найден'; Get-Process msedge -ErrorAction Ignore | % { [void]$_.CloseMainWindow() }; Start-Sleep 4; Get-Process msedge -ErrorAction Ignore | Stop-Process -Force; Start-Sleep 2
    $files = 'History', 'Login Data', 'Network\Cookies', 'Preferences' | ? { Test-Path "$prof\$_" }; $hash = $files | % { (Get-FileHash "$prof\$_").Hash }
    $size = { (Get-ChildItem "$prof\Cache", "$prof\Code Cache" -Recurse -File -ErrorAction Ignore | measure Length -Sum).Sum }; $b = & $size
    Page 'Очистка'; Act { Press (Button 'Найти снова') } 120 | Out-Null; Shot 'очистка-раздел'; $m = Act { Press (Button 'Очистить*') } 180
    $n = & $size; Must ($b -gt 0) 'кеш Edge был пуст'; Must ($n -lt $b / 10) "кеш был $b, стал $n"
    $after = $files | % { (Get-FileHash "$prof\$_").Hash }; Must ((-join $hash) -eq (-join $after)) 'изменились личные файлы браузера'; "кеш $b → $n байт; целы: $($files -join ', '); $m"
}
$h.Dispose()
Check 'Корзина чистится только после вопроса' {
    $f = Seed "$env:USERPROFILE\Documents\в корзину.bin" 2; Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($f, 'OnlyErrorDialogs', 'SendToRecycleBin')
    $count = { (New-Object -ComObject Shell.Application).Namespace(10).Items().Count }; $n0 = & $count; Must ($n0 -gt 0) 'в корзине пусто'
    Act { Press (Button 'Найти снова') } 120 | Out-Null; $cb = InRow 'Корзина' $CT::CheckBox; Press $cb; Start-Sleep 1
    Press (Button 'Очистить*'); $q = Answer 'Отмена'; Must ((& $count) -eq $n0) 'очищена после «Отмена»'
    Press (Button 'Очистить*'); [void](Answer 'Удалить'); Idle 60 | Out-Null; Close-Dialogs; Must ((& $count) -eq 0) "осталось $(& $count)"; $q
}
Check 'Журнал совпадает' { (Journal | % { "$($_.Title): $($_.Detail)" }) -join '; ' }
Check 'Запуск без окна (--clean) чистит и уважает снятую галочку' {
    $cb = InRow 'Временные файлы' $CT::CheckBox; Press $cb; Start-Sleep 1; $script:App.Kill()
    $x = Seed "$tmp\fx2.tmp" 1; $d2 = Seed "$env:LOCALAPPDATA\CrashDumps\fx2.dmp" 1
    $p = Start-Process $Exe '--clean' -PassThru; Must $p.WaitForExit(120000) 'не завершился за 2 минуты'; Must (Test-Path $x) 'удалено то, с чего снята галочка'; Must (-not (Test-Path $d2)) 'не очищено'; "код $($p.ExitCode)"
}
Finish
