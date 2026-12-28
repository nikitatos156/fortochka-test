# Несколько дисков: карточки, подсчёт, предупреждение на Обзоре, обслуживание выбранного
. "$PSScriptRoot/lib.ps1"
$l = Free-Letter; Add-Disk $l; New-Item -ItemType Directory -Force "${l}:\Фильмы" | Out-Null; [IO.File]::WriteAllBytes("${l}:\Фильмы\a.mkv", [byte[]]::new(300MB))
$cards = { @(All $CT::Button | % { $_.Current.Name } | ? { $_ -like 'Посчитать папки: *' }) }
Start-Fortochka; Page 'Место на диске'; Shot 'карточки'
Check 'Карточки: все постоянные диски' {
    $c = & $cards; $v = @([IO.DriveInfo]::GetDrives() | ? { $_.DriveType -eq 'Fixed' -and $_.IsReady -and $_.TotalSize -gt 0 }); Must ($c.Count -eq $v.Count) "на экране $($c.Count), в Windows $($v.Count): $($c -join ' | ')"
    foreach ($d in $v) { Must ($c | ? { $_ -like "*Диск $($d.Name[0])*" }) "нет диска $($d.Name)" }; $c -join ' | '
}
Check 'Посчитать второй диск' { Press (Button "Посчитать папки: Диск $l*"); $e = Idle 60; if ($e) { throw $e }; $h = WaitFor 'итог' 10 { Texts | ? { $_ -like "${l}:\,*" } | select -First 1 }; Shot 'второй-диск'; Must ($h -match '3\d\d\sМБ') $h; [void](Button 'Открыть папку Фильмы'); $h }
Check 'Обзор предупреждает, когда мало места на другом диске' {
    $n = [int64]((Get-Volume $l).SizeRemaining - 25MB); [IO.File]::WriteAllBytes("${l}:\полный.bin", [byte[]]::new($n)); Page 'Обзор'; Key 0x74; Start-Sleep 3; Idle 90 | Out-Null; Start-Sleep 2; Shot 'обзор-мало-места'; $t = Texts; $c = Get-Volume C
    if ($c.SizeRemaining -lt $c.Size * 0.15) { Must (-not ($t | ? { $_ -eq "Диск $l" })) 'другой диск заслонил системный'; Skip 'на системном диске этой машины самому мало места, Обзор верно говорит о нём' }
    $i = [array]::IndexOf($t, "Диск $l"); Must ($i -ge 0) "нет предупреждения: $($t -join ' / ')"; $r = $t[$i..($i + 2)] -join ' / '; Must ($r -like '*Мало места*') $r; $r
}
Check 'F5 в «Месте на диске» обновляет карточки' { Page 'Место на диске'; $a = (& $cards) -like "*Диск $l*"; Remove-Item "${l}:\полный.bin"; Key 0x74; $b = WaitFor 'новые цифры' 15 { $x = (& $cards) -like "*Диск $l*"; if ("$x" -ne "$a") { $x } }; "$a → $b" }
Page 'Обслуживание'; $name = 'Какой диск проверять и оптимизировать'
Check 'Выбор диска в «Обслуживании»' {
    Must (Texts | ? { $_ -eq 'Оптимизировать диск C' }) 'сначала должен быть выбран C'; $cb = WaitFor 'список дисков' 10 { One $CT::ComboBox $name }; $p = $cb.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern); $p.Expand(); Start-Sleep 1; Shot 'выбор-диска'
    $it = @(All $CT::ListItem "Диск $l") + @($AE::RootElement.FindAll('Children', [Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty, $script:App.Id)) | % { All $CT::ListItem "Диск $l" $_ }) | select -First 1
    if ($it) { Press $it; try { $p.Collapse() } catch { } } else { $p.Collapse(); $cb.SetFocus(); foreach ($i in 1..9) { if (Texts | ? { $_ -eq "Оптимизировать диск $l" }) { break }; Key 0x28; Start-Sleep -Milliseconds 300 } }
    WaitFor "задачи диска $l" 10 { Texts | ? { $_ -eq "Проверить диск $l на ошибки" } } | Out-Null; Shot 'обслуживание-второй'; "выбран $l, способ: $(if ($it) {'список'} else {'клавиатура'})"
}
foreach ($title in "Проверить диск $l на ошибки", "Оптимизировать диск $l") {
    Check $title { $old = Texts; Press (InRow $title $CT::Button 'Запустить'); $q = Idle 200; $n = @(Texts | ? { $_ -notin $old }) -join ' // '; Shot "$title"; Close-Dialogs; $j = Journal | select -Last 1; Must ("$($j.Title) $($j.Detail)" -like "*диск* $l*") "журнал: $($j.Title): $($j.Detail); экран: $q $n"; "экран: $q $n; журнал: $($j.Title): $($j.Detail)" }
}
Check 'Диск отключили: карточка и выбор исчезают' { Remove-Disk $l; Page 'Место на диске'; Key 0x74; WaitFor 'карточка исчезла' 15 { -not ((& $cards) -like "*Диск $l*") } | Out-Null; Page 'Обслуживание'; Key 0x74; WaitFor 'снова диск C' 15 { Texts | ? { $_ -eq 'Оптимизировать диск C' } } | Out-Null; 'вернулся диск C' }
Finish
