# Много запусков подряд: окно должно появляться каждый раз
. "$PSScriptRoot/lib.ps1"
foreach ($i in 1..4) {
    Check "Запуски, серия $i" { $s = @(); foreach ($j in 1..5) { if ($i % 2) { Remove-Item $Data -Recurse -Force -ErrorAction Ignore }; $t = [Diagnostics.Stopwatch]::StartNew(); Start-Fortochka; $s += [math]::Round($t.Elapsed.TotalSeconds, 1); if (InDialog) { throw (Dialog).Text } }; "секунды: $($s -join ', ')" }
}
Finish
