# Раздел «Здоровье» против Get-PhysicalDisk, минута наблюдения и диск, подключённый на ходу
. "$PSScriptRoot/lib.ps1"
$w = powershell.exe -NoProfile -Command '[Console]::OutputEncoding=[Text.Encoding]::UTF8; ConvertTo-Json -Compress @(Get-PhysicalDisk | % { $c = $_ | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue; [pscustomobject]@{ Id=$_.DeviceId; Name=$_.FriendlyName; Serial="$($_.SerialNumber)".Trim(); Health="$($_.HealthStatus)"; Media="$($_.MediaType)"; Bus="$($_.BusType)"; T=$c.Temperature; Wear=$c.Wear; Hours=$c.PowerOnHours; Letters=(@(Get-Partition -DiskNumber $_.DeviceId -ErrorAction SilentlyContinue | ? DriveLetter | % DriveLetter) -join ",") } })' | ConvertFrom-Json
$w | % { Say "Windows: $($_ | select * -ExcludeProperty Serial | ConvertTo-Json -Compress)" }
$ready = { Texts | ? { $_ -match 'температур' -and $_ -notmatch 'процессора' } }
Start-Fortochka; Page 'Здоровье'; WaitFor 'показания' 60 $ready | Out-Null; WaitFor 'конец проверки' 60 { Button 'Проверить снова' } | Out-Null; Shot 'здоровье'; $t = Texts; Say "ТЕКСТ :: $($t -join ' / ')"
foreach ($d in $w) {
    Check "Диск $($d.Id) $($d.Letters)" {
        $i = -1; for ($k = 0; $k -lt $t.Count; $k++) { if ($t[$k] -like "*$($d.Name.Trim())" -and (-not $d.Letters -or $t[$k] -like "*$($d.Letters[0])*:*")) { $i = $k; break } }; Must ($i -ge 0) "диска нет на экране: $($t -join ' / ')"
        $row = $t[$i..($i + 4)] -join ' / '; if ($d.Health -eq 'Healthy') { Must ($row -like '*не сообщает о проблемах*') $row }
        if ($row -match 'емпература (\d+)') { $n = [int]$Matches[1]; Must ($n -ge 10 -and $n -le 120) "невозможная температура: $row"; if ($d.T -ge 10) { Must ([math]::Abs($n - $d.T) -le 5) "Windows: $($d.T) °C; $row" } } elseif ($d.T -ge 10) { throw "Windows: $($d.T) °C, на экране нет: $row" }
        "$row; Windows: $($d.Health), $($d.Media), $($d.Bus), $($d.T) °C, износ $($d.Wear), часов $($d.Hours)"
    }
}
Check 'Батарея и видеокарта: на этих машинах их нет, раздел не показывает пустой блок' {
    $b = @(Get-CimInstance Win32_Battery -ErrorAction Ignore).Count; $nv = Test-Path "$env:windir\System32\nvidia-smi.exe"; $shown = [bool]($t | ? { $_ -eq 'Батарея и видеокарта' }); Must ($shown -eq ($b -gt 0 -or $nv)) "блок на экране: $shown; батарей $b, NVIDIA $nv"
    Must (@(Get-ChildItem ([IO.Path]::GetTempPath()) -Filter 'fortochka-*.xml').Count -eq 0) 'остался временный отчёт'; "батарей $b, NVIDIA: $nv, блок на экране: $shown"
}
Check 'Скопировать показания: текст есть, серийных номеров нет' {
    Set-Clipboard 'пусто'; Press (Button 'Скопировать показания'); $c = WaitFor 'буфер обмена' 15 { $x = Get-Clipboard -Raw; if ($x -like 'Форточка 2.2*') { $x } }
    foreach ($d in $w) { Must ($c -like "*$($d.Name.Trim())*") "нет диска $($d.Name)"; if ($d.Serial.Length -ge 4) { Must ($c -notlike "*$($d.Serial)*") 'в тексте есть серийный номер' } }; $c
}
Check 'Кнопка «Проверить снова» и F5' { Press (Button 'Проверить снова'); Start-Sleep 1; WaitFor 'конец' 40 { Button 'Проверить снова' } | Out-Null; Must (& $ready) 'показаний нет'; Key 0x74; Start-Sleep 1; WaitFor 'конец' 40 { Button 'Проверить снова' } | Out-Null; Must (& $ready) 'после F5 показаний нет'; 'показания на месте' }
Check 'Раздел открыт две минуты: память, дескрипторы и фокус' {
    function Use { $script:App.Refresh(); [pscustomobject]@{ Mb = [int]($script:App.PrivateMemorySize64 / 1MB); H = $script:App.HandleCount; Cpu = $script:App.TotalProcessorTime.TotalSeconds } }
    $b = Button 'Скопировать показания'; try { $b.SetFocus() } catch { }; Start-Sleep 1; $had = $b.Current.HasKeyboardFocus; Start-Sleep 30; $a = Use; $m = @(); $lost = 0
    foreach ($i in 1..8) { foreach ($j in 1..15) { Start-Sleep 1; if ($had -and -not $b.Current.HasKeyboardFocus) { $lost++ } }; $u = Use; $m += $u; Say "  $($u | ConvertTo-Json -Compress)" }
    $z = $m[-1]; Must ($z.H - $a.H -le 40) "дескрипторы $($a.H) → $($z.H)"; Must ($z.Mb - $a.Mb -le 30) "память $($a.Mb) → $($z.Mb)"; Must ($lost -eq 0) "фокус пропадал $lost раз"; Must (@(Get-Process powercfg, nvidia-smi -ErrorAction Ignore).Count -eq 0) 'остались вспомогательные программы'
    "память $($a.Mb) → $($z.Mb) МБ, дескрипторы $($a.H) → $($z.H), процессор $([math]::Round($z.Cpu - $a.Cpu, 1)) с за 120 с, фокус $(if ($had) {'на месте'} else {'поставить не удалось, не проверен'})"
}
Check 'Показания обновляются сами: новый диск появляется и исчезает' {
    $l = Free-Letter; Add-Disk $l; $c = [Diagnostics.Stopwatch]::StartNew(); $r = WaitFor 'диск на экране' 60 { Texts | ? { $_ -like "Диск ${l}: *" } }; $s = [int]$c.Elapsed.TotalSeconds; Shot 'здоровье-два-диска'; $x = Texts; Say "ТЕКСТ :: $($x -join ' / ')"
    Remove-Disk $l; $c.Restart(); WaitFor 'диск исчез' 60 { -not (Texts | ? { $_ -like "Диск ${l}: *" }) } | Out-Null; "«$r» появился через $s с, исчез через $([int]$c.Elapsed.TotalSeconds) с"
}
Finish
