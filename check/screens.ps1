# Все разделы открываются на настоящей Windows и показывают данные
. "$PSScriptRoot/lib.ps1"
Check 'Запуск' { $t = [Diagnostics.Stopwatch]::StartNew(); Start-Fortochka; "окно и осмотр за $([int]$t.Elapsed.TotalSeconds) с" }
$pages = @(All $CT::ListItem | % { $_.Current.Name })
Say "Разделы: $($pages -join ', ')"
Check 'Экранный диктор: понятные имена разделов и кнопок' { $bad = @(All $CT::ListItem) + @(All $CT::Button) | % { $_.Current.Name } | ? { -not $_ -or $_ -match 'Avalonia|Fortochka\.|NavItem' } | % { "$_"[0..60] -join '' }; Must ($bad.Count -eq 0) "диктор прочтёт: $($bad -join ' | ')"; 'есть' }
Check 'Номер версии внизу меню' { $v = Texts | ? { $_ -like 'Версия *' }; Must ($v -eq 'Версия 2.2.1') "на экране: $v"; $v }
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
