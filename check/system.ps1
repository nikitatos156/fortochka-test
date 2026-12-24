# Проверка и ремонт средствами Windows через кнопки «Запустить»
param([string]$What)
. "$PSScriptRoot/lib.ps1"
Start-Fortochka; Page 'Обслуживание'
function Task($title, $sec) {
    Check $title {
        $t = [Diagnostics.Stopwatch]::StartNew(); $seen = [Collections.Generic.List[int]]::new(); $old = Texts
        Press (InRow $title $CT::Button 'Запустить'); Start-Sleep 1
        if (InDialog) { [void](Answer 'Сбросить') }
        while ($t.Elapsed.TotalSeconds -lt $sec) {
            if (InDialog) { break }; $b = All $CT::ProgressBar | select -First 1; if (-not $b) { Start-Sleep -Milliseconds 400; if (-not (Busy)) { break } }
            try { $v = [int]$b.GetCurrentPattern([Windows.Automation.RangeValuePattern]::Pattern).Current.Value; if ($v -notin $seen) { $seen.Add($v) } } catch { }
            if ($seen.Count -eq 5) { Shot "$title-ход" }; Start-Sleep -Milliseconds 700
        }
        Must ($t.Elapsed.TotalSeconds -lt $sec) "не закончилось за $sec с, проценты: $($seen -join ',')"
        $q = if (InDialog) { (Dialog).Text } else { @(Texts | ? { $_ -notin $old }) -join ' // ' }; Shot "$title-итог"; Close-Dialogs; $j = (Journal | select -Last 1)
        "$([int]$t.Elapsed.TotalSeconds) с; проценты: $(($seen | select -First 12) -join ',') … $($seen | select -Last 1); экран: $q; журнал: $($j.Detail)"
    }
}
switch ($What) {
    'sfc' { Task 'Проверить системные файлы' 2700; Say "CBS: $((Select-String -Path C:\Windows\Logs\CBS\CBS.log -Pattern '\[SR\] (Verify complete|Repair complete|Cannot repair)' | select -Last 3 | % Line) -join ' | ')" }
    'dism' { Task 'Восстановить образ Windows' 2700 }
    'winsxs' { Task 'Убрать старые версии компонентов' 3000 }
    'quick' { Task 'Оптимизировать диск C' 1800; Task 'Проверить диск C на ошибки' 1200; Task 'Очистить кеш DNS' 60; Task 'Сбросить сетевые настройки' 60 }
}
# Для сверки: та же утилита напрямую
if ($What -eq 'quick') { foreach ($c in 'defrag.exe C: /O /U', 'chkdsk.exe C: /scan') { cmd /c $c | select -Last 6 | % { Say "  $c :: $_" }; Say "  $c код $LASTEXITCODE" } }
if ($What -eq 'dism') { cmd /c 'dism /Online /Cleanup-Image /CheckHealth' | select -Last 4 | % { Say "  dism :: $_" } }
Finish
