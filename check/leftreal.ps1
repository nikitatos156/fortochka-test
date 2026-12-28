# Вопрос об оставшихся папках после настоящих программ: деинсталлятор уже закончил или ещё удаляет?
. "$PSScriptRoot/lib.ps1"
$keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
function Look($d) { if (-not (Test-Path $d)) { return 'папки нет' }; $f = @(Get-ChildItem $d -Recurse -File -Force -ErrorAction Ignore); "$($f.Count) файлов, $([math]::Round(($f | measure Length -Sum).Sum / 1MB, 2)) МБ: $(($f | select -First 6 | % { $_.FullName.Substring($d.Length) }) -join ', ')" }
Start-Fortochka
foreach ($mask in 'Mozilla Firefox*', 'ImageMagick*', 'OpenSSL*', '7-Zip*', 'GitHub CLI*', 'CMake*') {
    $p = Get-ItemProperty $keys -ErrorAction Ignore | ? { $_.DisplayName -like $mask -and $_.UninstallString } | select -First 1; if (-not $p) { continue }
    Check "После «$($p.DisplayName)»" {
        $n = $p.DisplayName.Trim(); $procs = @(Get-Process | % Id); Page 'Обзор'; Page 'Программы'; TabTo 'Установленные'; $e = WaitFor 'поле поиска' 10 { All $CT::Edit | select -First 1 }; $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($n); Start-Sleep 1; $before = [Fx.Win]::Tops() | % { ($_ -split "`t")[0] }
        Press (InRow $n $CT::Button 'Удалить'); [void](Answer 'Удалить'); $log = Drive-Uninstaller ('Yes', 'Finish', 'Close', 'Uninstall', 'Next >', 'Next', 'OK') $before
        if (-not (InDialog)) { return "вопроса нет; нажато: $log" }
        $q = (Dialog).Text; $dirs = @([regex]::Matches($q, '(?m)[A-Z]:\\[^\r\n]+') | % { $_.Value.Trim() }); $new = { @(Get-Process | ? { $_.Id -notin $procs -and $_.Name -notmatch 'conhost|svchost|dllhost|WmiPrvSE|SearchHost|backgroundTask' } | % Name) -join ', ' }
        Say "  вопрос: $($q -replace '\s+', ' ')"; Say "  нажато: $log; открытые окна: $(@([Fx.Win]::Tops() | ? { ($_ -split "`t")[0] -notin $before }) -join ' | ')"; $first = @{}; foreach ($d in $dirs) { $first[$d] = Look $d }
        $clock = [Diagnostics.Stopwatch]::StartNew(); foreach ($at in 0, 3, 10, 30, 60) {
            while ($clock.Elapsed.TotalSeconds -lt $at) { foreach ($w in [Fx.Win]::Tops()) { $h, $title, $owner = $w -split "`t"; if ($h -in $before -or [int]$owner -eq $script:App.Id) { continue }; $b = [Fx.Win]::Buttons([IntPtr][long]$h) | ? { ($_ -split "`t")[1] -in 'Finish', 'Close', 'OK', 'Yes' } | select -First 1; if ($b) { Say "  жму «$(($b -split "`t")[1])» в окне «$title»"; [void][Fx.Win]::PostMessage([IntPtr][long](($b -split "`t")[0]), 0xF5, 0, 0) } }; Start-Sleep 1 }
            foreach ($d in $dirs) { Say "  через $at с: ${d}: $(Look $d); новые процессы: $(& $new)" }
        }
        Answer 'Оставить' | Out-Null; $gone = @($dirs | ? { -not (Test-Path $_) }); Must ($gone.Count -eq 0) "спросила раньше времени, деинсталлятор сам убрал: $(($gone | % { "$_ ($($first[$_]))" }) -join '; ')"; ($dirs | % { "$_ при вопросе: $($first[$_]); через минуту: $(Look $_)" }) -join ' ;; '
    }
}
Finish
