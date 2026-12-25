# «Здоровье» против Get-PhysicalDisk и Get-StorageReliabilityCounter
. "$PSScriptRoot/lib.ps1"
$w = powershell.exe -NoProfile -Command '[Console]::OutputEncoding=[Text.Encoding]::UTF8; @(Get-PhysicalDisk | % { $c = $_ | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue; [pscustomobject]@{ Id=$_.DeviceId; Name=$_.FriendlyName; Health="$($_.HealthStatus)"; Media="$($_.MediaType)"; Bus="$($_.BusType)"; Size=$_.Size; T=$c.Temperature; Wear=$c.Wear; Hours=$c.PowerOnHours; RE=$c.ReadErrorsUncorrected; WE=$c.WriteErrorsUncorrected; Letters=(@(Get-Partition -DiskNumber $_.DeviceId -ErrorAction SilentlyContinue | ? DriveLetter | % DriveLetter) -join ",") } }) | ConvertTo-Json -Compress' | ConvertFrom-Json
$w | % { Say "Windows: $($_ | ConvertTo-Json -Compress)" }
Start-Fortochka; Page 'Место на диске'; TabTo 'Здоровье'; WaitFor 'показания' 60 { Texts | ? { $_ -match 'температур' -and $_ -notmatch 'процессора' } } | Out-Null; Shot 'здоровье'; $t = Texts; Say "ТЕКСТ :: $($t -join ' / ')"
foreach ($d in $w) {
    Check "Диск $($d.Id) $($d.Letters)" {
        $i = -1; for ($k = 0; $k -lt $t.Count; $k++) { if ($t[$k] -like "*$($d.Name.Trim())" -and (-not $d.Letters -or $t[$k] -like "*$($d.Letters[0])*:*")) { $i = $k; break } }; Must ($i -ge 0) "диска нет на экране: $($t -join ' / ')"
        $row = $t[$i..($i + 4)] -join ' / '; if ($d.Health -eq 'Healthy') { Must ($row -like '*не сообщает о проблемах*') $row } ; if ($d.T -gt 0) { Must ($row -like "*$($d.T)*°C*") "Windows: $($d.T) °C; $row" } elseif ($d.Bus -ne 'NVMe') { Must ($row -like '*емпературу не сообщает*') $row }
        "$row; Windows: $($d.Health), $($d.Media), $($d.Bus), $($d.T) °C, износ $($d.Wear), часов $($d.Hours)"
    }
}
Check 'Кнопка «Проверить снова»' { Press (Button 'Проверить снова'); Start-Sleep 1; [void](Button 'Проверить снова'); $n = Texts; Must (@($n | ? { $_ -match 'не сообщает' }).Count -gt 0) ($n -join ' / '); 'прочитано снова' }
Finish
