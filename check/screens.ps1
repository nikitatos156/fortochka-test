# Все разделы открываются на настоящей Windows и показывают данные
. "$PSScriptRoot/lib.ps1"
Check 'Запуск' { $t = [Diagnostics.Stopwatch]::StartNew(); Start-Fortochka; "окно и осмотр за $([int]$t.Elapsed.TotalSeconds) с" }
$pages = @(All $CT::ListItem | % { $n = $_.Current.Name; if (-not $n -or $n -like 'Fortochka*') { $n = (One $CT::Text $null $_).Current.Name }; $n })
Say "Разделы: $($pages -join ', ')"
$i = 0
foreach ($p in $pages) {
    $i++
    Check "Раздел «$p»" {
        Page $p; Shot ("{0:00}-{1}" -f $i, $p)
        if (InDialog) { $d = Dialog; Close-Dialogs; throw "сразу показан вопрос: $($d.Text)" }
        Say "ТЕКСТ $p :: $((Texts) -join ' / ')"
        Say "КНОПКИ $p :: $((All $CT::Button | % { $_.Current.Name } | select -Unique) -join ' / ')"
        'открылся без ошибок'
    }
}
Finish
