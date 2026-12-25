# «Что тормозит»: цифры против счётчиков Windows, закрытие программ, автозагрузка
. "$PSScriptRoot/lib.ps1"
$fx = New-Probe; $cores = [Environment]::ProcessorCount; $ram = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
Say "ядер $cores, памяти $([int]($ram/1GB)) ГБ, диски: $((Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk | % Name) -join '; ')"
function Load-On([string[]]$a) { $script:P = Start-Process $fx $a -PassThru; Start-Sleep 3 }
function Load-Off { if ($script:P -and -not $script:P.HasExited) { $script:P.Kill(); $script:P.WaitForExit() } }
function Slow { Page 'Обзор'; Page 'Программы'; WaitFor 'замер' 40 { Texts | ? { $_ -match '^процессор \d' } } | Out-Null; Start-Sleep 9 }
function Row($name) { $t = @(Texts); for ($i = 0; $i -lt $t.Count - 1; $i++) { if ($t[$i] -eq $name -and $t[$i + 1] -match '^процессор') { return [pscustomobject]@{ Name = $name; Numbers = $t[$i + 1]; Advice = $t[$i + 2] } } } }
function Num($s, $re) { $m = [regex]::Match($s, $re); if ($m.Success) { [double]($m.Groups[1].Value -replace ',', '.') } else { -1 } }
function Bytes($s) { $m = [regex]::Match($s, '([\d,]+)\s(КБ|МБ|ГБ)'); [double]($m.Groups[1].Value -replace ',', '.') * @{ 'КБ' = 1KB; 'МБ' = 1MB; 'ГБ' = 1GB }[$m.Groups[2].Value] }
# То, что говорит сама Windows, за те же секунды
function Windows-Says($sec = 6) {
    $r = Get-Counter '\Processor(_Total)\% Processor Time', '\PhysicalDisk(*)\% Idle Time', '\Process(fxload)\% Processor Time', '\Process(fxload)\Working Set - Private', '\Process(fxload)\IO Data Bytes/sec' -SampleInterval 2 -MaxSamples ([int]($sec / 2)) -ErrorAction SilentlyContinue
    $avg = { param($k) ($r.CounterSamples | ? Path -like $k | measure CookedValue -Average).Average }
    $disk = $r.CounterSamples | ? { $_.Path -like '*idle time' -and $_.InstanceName -like '*c:*' } | measure CookedValue -Average
    [pscustomobject]@{ Cpu = & $avg '*processor(_total)*'; Fx = (& $avg '*process(fxload)\% processor*') / $cores; Mem = & $avg '*working set - private'; Io = (& $avg '*io data bytes*') / 1MB; Disk = [math]::Max(0, 100 - $disk.Average) }
}
Start-Fortochka
Check 'Без нагрузки' { Slow; $w = Windows-Says; Shot 'тормозит-покой'; $t = Texts; Say "ТЕКСТ :: $($t -join ' / ')"; "экран: $($t | ? { $_ -match 'тормозит\.|занят на|Свободно \d' }); Windows: процессор $([int]$w.Cpu) %, диск C $([int]$w.Disk) %" }
Check 'Процессор: как у Windows' {
    Load-On "cpu=$([math]::Max(1, [int]($cores / 2)))"; Slow; $w = Windows-Says; $r = Row 'Проба нагрузки'; Shot 'тормозит-процессор'; Must $r "программы нет в списке: $((Texts) -join ' / ')"
    $n = Num $r.Numbers 'процессор ([\d,]+)'; $all = Num ((Texts | ? { $_ -match 'Процессор занят на' }) -join ' ') 'занят на ([\d,]+)'
    Must ([math]::Abs($n - $w.Fx) -le 8) "программа: $n %, Windows: $([int]$w.Fx) %"; Must ([math]::Abs($all - $w.Cpu) -le 20) "всего: $all %, Windows: $([int]$w.Cpu) %"; "$($r.Numbers) («$($r.Advice)»), Windows: $([math]::Round($w.Fx,1)) %; всего $all %, Windows: $([int]$w.Cpu) %"
}
Check 'Обзор называет, кто занимает процессор' { Page 'Обзор'; $m = WaitFor 'строка на Обзоре' 30 { Texts + @(All $CT::Button | % { $_.Current.Name }) | ? { $_ -like 'Больше всех занимает процессор*' } | select -First 1 }; Shot 'обзор-нагрузка'; Must ($m -like '*Проба нагрузки*') $m; $m }
Load-Off
Check 'Память: как в Диспетчере задач' {
    $mb = [int]($ram / 1MB * 0.3); if ($mb -gt 1900) { $mb = 1900 }; Load-On "mem=$mb"; Start-Sleep 5; Slow; $w = Windows-Says; $r = Row 'Проба нагрузки'; Shot 'тормозит-память'; Must $r "программы нет в списке: $((Texts) -join ' / ')"
    $n = Bytes ([regex]::Match($r.Numbers, 'память (.*?), чт').Groups[1].Value); Must ([math]::Abs($n - $w.Mem) -le 0.06 * $w.Mem) "программа: $([int]($n/1MB)) МБ, Windows: $([int]($w.Mem/1MB)) МБ"; "$($r.Numbers) («$($r.Advice)»); Windows: $([int]($w.Mem/1MB)) МБ"
}
Load-Off
Check 'Диск: как у Windows' {
    Load-On 'disk=1'; Slow; $w = Windows-Says; $r = Row 'Проба нагрузки'; Shot 'тормозит-диск'; Must $r "программы нет в списке: $((Texts) -join ' / ')"; $h = (Texts | ? { $_ -match 'занят на|тормозит' }) -join ' '
    $io = Num $r.Numbers 'запись ([\d,]+)'; $d = Num $h 'Диск[^.]* занят на ([\d,]+)'; Must ($w.Disk -lt 25 -or $d -ge 0) "Windows: диск занят на $([int]$w.Disk) %, на экране: $h"; Must ($d -lt 0 -or [math]::Abs($d - $w.Disk) -le 20) "диск: $d %, Windows: $([int]$w.Disk) %"
    Must ([math]::Abs($io - $w.Io) -le [math]::Max(5, 0.35 * $w.Io)) "запись: $io МБ/с, Windows: $([int]$w.Io)"; "$h; $($r.Numbers) («$($r.Advice)»); Windows: диск $([int]$w.Disk) %, $([int]$w.Io) МБ/с"
}
Load-Off
Check 'Закрыть программу с двумя окнами' {
    Load-On 'cpu=1', 'win=2'; Slow; Press (Button 'Закрыть программу Проба нагрузки'); $ids = @(Get-Process FxLoad | % Id); $n = @([Fx.Win]::Tops() | ? { [int]($_ -split "`t")[2] -in $ids -and ($_ -split "`t")[1] -like 'Проба*' }).Count; $q = Answer 'Закрыть программу'; Must ($n -ge 2 -and $q -like "*все окна*$n*") "вопрос: $q; окон в Windows: $n, процессов $($ids.Count)"
    WaitFor 'закрытие' 12 { -not (Get-Process FxLoad -ErrorAction Ignore) } | Out-Null; $m = WaitFor 'сообщение' 8 { Texts | ? { $_ -like '«Проба нагрузки»*' } | select -First 1 }; Must ($m -like '*закрыта*') $m; "$q >> $m"
}
Load-Off
Check 'Программа не хочет закрываться: не убиваем' {
    Load-On 'cpu=1', 'refuse=1'; Slow; Press (Button 'Закрыть программу Проба нагрузки'); [void](Answer 'Закрыть программу'); $m = WaitFor 'сообщение' 15 { Texts | ? { $_ -like '«Проба нагрузки»*' } | select -First 1 }; Must (-not $script:P.HasExited) 'программа завершена силой'; Must ($m -like '*ещё работает*') $m; $m
}
Check 'Нет английских названий частей Windows' { Page 'Обзор'; Slow; $t = Texts; Must (-not ($t -match '^(Secure System|Registry|Memory Compression|System)$')) ($t -join ' / '); ($t | ? { $_ -like '*часть Windows*' }) -join '; ' }
Check 'Части Windows закрывать не предлагаем' { $b = @(All $CT::Button | % { $_.Current.Name } | ? { $_ -like 'Закрыть программу*' }); Must (-not ($b -match 'Проводник|Форточка|Служб|Windows|Защитник')) ($b -join '; '); $b -join '; ' }
# Запись добавляем только сейчас: раньше её успевал запустить Проводник при входе, и копий становилось две
New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction Ignore | Out-Null; Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' FxLoad "`"$fx`" win=1"
Check 'Не запускать вместе с Windows' {
    Slow
    Press (Button 'Не запускать вместе с Windows: Проба нагрузки'); $m = WaitFor 'сообщение' 10 { Texts | ? { $_ -like '*больше не запускается*' } | select -First 1 }
    $b = (gp 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run').FxLoad[0]; Must ($b % 2 -eq 1) "байт $b"; Must (-not (All $CT::Button | ? { $_.Current.Name -like 'Не запускать*Проба*' })) 'кнопка осталась'; $m
}
Load-Off
Check 'Сама программа почти не грузит компьютер' { Slow; $a = $script:App; $a.Refresh(); $c = $a.TotalProcessorTime; Start-Sleep 20; $a.Refresh(); $x = ($a.TotalProcessorTime - $c).TotalSeconds / 20 / $cores * 100; Must ($x -lt 10) "занимает $([math]::Round($x,1)) %"; "$([math]::Round($x,1)) % процессора, память $([int]($a.PrivateMemorySize64/1MB)) МБ" }
Finish
