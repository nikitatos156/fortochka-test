# «Что изменилось»: журнал Windows, место, память
. "$PSScriptRoot/lib.ps1"
$b = @(); $k = @(); try { $b = @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = 100 } -ErrorAction Stop) } catch { Say "журнал 100: $($_.Exception.Message)" }; try { $k = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Boot'; Id = 27 } -ErrorAction Stop) } catch { Say "журнал 27: $($_.Exception.Message)" }
Say "событий 100: $($b.Count), 27: $($k.Count)"; $b | select -First 5 | % { $x = ([xml]$_.ToXml()).Event.EventData.Data; Say "  100: $(($x | ? Name -in 'BootStartTime','MainPathBootTime','BootTime','BootIsRebootAfterInstall' | % { "$($_.Name)=$($_.'#text')" }) -join ' ')" }; $k | select -First 5 | % { Say "  27: $($_.TimeCreated) $((([xml]$_.ToXml()).Event.EventData.Data | % { "$($_.Name)=$($_.'#text')" }) -join ' ')" }
Start-Fortochka; Page 'История'; WaitFor 'сравнение' 60 { Texts | ? { $_ -like 'Занято памяти' } } | Out-Null; Shot 'изменилось'; $t = Texts; Say "ТЕКСТ :: $($t -join ' / ')"
function Snap { Get-Content "$Data\before.json" -Raw | ConvertFrom-Json }
Check 'Включение Windows: то, что есть в журнале' { $s = Snap; $v = $t | ? { $_ -match 'включени|Включени' }; Must ($s.Boots.Count -eq [math]::Min(60, $b.Count)) "записей: $($s.Boots.Count), в Windows $($b.Count)"; if ($b.Count) { Must ($s.Boots[0].DesktopMs -gt 0) 'нулевое время' }; "записей $($s.Boots.Count); $($s.Boots | select -First 2 | ConvertTo-Json -Compress); $($v -join ' / ')" }
Check 'Память и место как у Windows' {
    $s = Snap; $os = Get-CimInstance Win32_OperatingSystem; $used = ($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB; $v = Get-Volume C
    Must ([math]::Abs($s.MemoryUsedGb - $used) -lt 1) "память: $($s.MemoryUsedGb), Windows $used"; Must ([math]::Abs($s.DiskFree - $v.SizeRemaining) -lt 1GB) "место: $($s.DiskFree), Windows $($v.SizeRemaining)"; "память $([math]::Round($s.MemoryUsedGb,1)) ГБ, Windows $([math]::Round($used,1)); свободно $([int]($s.DiskFree/1GB)) ГБ, Windows $([int]($v.SizeRemaining/1GB))"
}
Check 'Меньше места после большого файла' {
    $f = 'C:\fx-big.bin'; fsutil file createnew $f 3221225472 | Out-Null; Page 'Обзор'; Page 'История'; $m = WaitFor 'сравнение' 40 { Texts | ? { $_ -like 'Свободного места*' } | select -First 1 }; Shot 'изменилось-место'; Must ($m -match 'меньше на (2,9|3|3,\d+)\sГБ') $m; $m
}
Check 'Запомнить текущее состояние' {
    $a = Snap; Press (Button 'Запомнить текущее состояние'); [void](Answer 'Отмена'); Start-Sleep 1; Must ((Snap).WhenUtc -eq $a.WhenUtc) 'после «Отмена» замер сменился'
    Press (Button 'Запомнить текущее состояние'); $q = Answer 'Запомнить'; Idle 60 | Out-Null; Start-Sleep 1; Must ((Snap).WhenUtc -ne $a.WhenUtc) 'замер не сменился'; Must (@(Texts | ? { $_ -like 'Почти не изменилось*' }).Count -gt 0) "экран: $((Texts) -join ' / ')"; $q
}
Check 'Повреждённый замер: объясняем и начинаем заново' { $script:App.Kill(); $script:App.WaitForExit(); '{"битый' | Set-Content "$Data\before.json"; Start-Fortochka; if (-not (InDialog)) { Page 'История' }; $e = (WaitFor 'объяснение' 15 { Dialog }).Text; Close-Dialogs; Must ($e -like '*повреждён*') "сообщение: $e"; $e }
Check 'Сравнение включений: медианы до и после' {
    if ($b.Count -lt 6) { Skip "в журнале записей: $($b.Count), нужно 6" }
    $script:App.Kill(); $script:App.WaitForExit(); $s = Snap; $all = @($s.Boots | sort { [datetime]$_.StartUtc }); $n = $all.Count - 3; $old = @($all | select -First $n); $new = @($all | select -Last 3)
    # «Было» ставим между настоящими включениями из журнала этой машины
    $s.Boots = @($old | sort { [datetime]$_.StartUtc } -Descending); $s.WhenUtc = ([datetime]$old[-1].StartUtc).ToUniversalTime().AddSeconds(30).ToString('o'); $s | ConvertTo-Json -Depth 5 | Set-Content "$Data\before.json" -Encoding utf8
    $med = { param($l) $v = @($l | % DesktopMs | sort); if ($v.Count % 2) { $v[($v.Count - 1) / 2] } else { ($v[$v.Count / 2 - 1] + $v[$v.Count / 2]) / 2 } }; $x = [math]::Round((& $med ($old | select -Last 5)) / 1000); $y = [math]::Round((& $med $new) / 1000)
    Start-Fortochka; if (InDialog) { throw (Dialog).Text }; Page 'История'; WaitFor 'сравнение' 60 { Texts | ? { $_ -like 'Занято памяти' } } | Out-Null; Shot 'включения'; $t = Texts; $i = [array]::IndexOf($t, 'Включение Windows'); $r = $t[$i..($i + 6)] -join ' / '
    Must ($r -like "*было: $x?с*" -and $r -like "*сейчас: $y?с*") "ждали $x и $y с, на экране: $r"; if ([math]::Abs($x - $y) -ge 2) { Must ($r -match "на $([math]::Abs($x - $y))\sс") "разность не $([math]::Abs($x - $y)): $r" }; $r
}
Finish
