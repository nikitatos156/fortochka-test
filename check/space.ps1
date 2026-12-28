# «Чем занято место»: размеры папок против настоящих
. "$PSScriptRoot/lib.ps1"
$d = 'C:\Проба место'; New-Item -ItemType Directory -Force "$d\Фильмы\Старые", "$d\Мелочь" | Out-Null
[IO.File]::WriteAllBytes("$d\Фильмы\Старые\a.mkv", [byte[]]::new(300MB)); [IO.File]::WriteAllBytes("$d\Фильмы\b.mkv", [byte[]]::new(200MB)); [IO.File]::WriteAllBytes("$d\Мелочь\c.bin", [byte[]]::new(100MB)); New-Item -ItemType Junction "$d\ссылка" -Target 'C:\Windows' | Out-Null
Start-Fortochka; Page 'Место на диске'
Check 'Посчитать папку' {
    Press (Button 'Выбрать папку'); Pick-Folder $d; $e = Idle 120; if ($e) { throw $e }; Shot 'место-папка'; $h = Texts | ? { $_ -like "$d*" } | select -First 1; Must ($h -match '6\d\d\sМБ|600') "заголовок: $h"
    Must (-not (All $CT::Text | ? { $_.Current.Name -match '\d\sГБ' -and $_.Current.Name -notlike 'свободно *' })) 'посчитана папка за ссылкой'; $h
}
Check 'Войти в папку и вернуться' { Press (Button 'Открыть папку Фильмы'); Start-Sleep 1; $a = Texts | ? { $_ -like "$d\Фильмы*" } | select -First 1; Must ($a -match '50\d\sМБ|500') "внутри: $a"; Press (Button 'Назад'); Start-Sleep 1; Must (Texts | ? { $_ -like "$d,*" }) 'не вернулись'; $a }
Check 'Весь диск C' {
    $t = [Diagnostics.Stopwatch]::StartNew(); Press (Button 'Посчитать папки: Диск C*'); $last = ''; $still = 0; while ($t.Elapsed.TotalSeconds -lt 1250) { Start-Sleep 15; if (InDialog) { throw (Dialog).Text }; $n = "$(Texts | ? { $_ -like 'Считаю: *' } | select -First 1)"; if (-not $n -and -not (Busy)) { break }; if ($n -eq $last) { $still++ } else { $still = 0 }; $last = $n; Say "  $([int]$t.Elapsed.TotalSeconds) с, процессор $([int]$script:App.TotalProcessorTime.TotalSeconds) с: $n"; Must ($still -lt 8) "две минуты стоит на месте: $n" }; Must ($t.Elapsed.TotalSeconds -lt 1250) "не закончилось за 1250 с, но движется: $last"; Shot 'место-диск'; $v = Get-Volume C; $used = ($v.Size - $v.SizeRemaining) / 1GB
    $h = WaitFor 'итог' 10 { Texts | ? { $_ -like 'C:\,*' } | select -First 1 }; $n = [double]([regex]::Match($h, '([\d,]+)\sГБ').Groups[1].Value -replace ',', '.'); $r = (All $CT::ListItem | % { $_.Current.Name } | select -Skip 10 -First 8) -join ', '
    Must ($n -gt $used * 0.6 -and $n -lt $used * 1.35) "на экране $h, Windows: занято $([int]$used) ГБ"; "$h за $([int]$t.Elapsed.TotalSeconds) с; Windows: занято $([math]::Round($used,1)) ГБ; $((Texts | ? { $_ -like '*Не удалось прочитать*' }) -replace '.*(Не удалось)','$1'); строки: $r"
}
Finish
