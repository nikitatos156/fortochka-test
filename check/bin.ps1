# Удаление файлов, которые в корзину не попадут: спросить обязана и программа, и Windows
. "$PSScriptRoot/lib.ps1"
$count = { (New-Object -ComObject Shell.Application).Namespace(10).Items().Count }
function Seed($p) { New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; [IO.File]::WriteAllBytes($p, [byte[]]::new(150MB)) }
function Find($folder) { Page 'Место на диске'; TabTo 'Большие файлы'; Press (Button 'Выбрать папку'); Pick-Folder $folder; Act { Press (Button 'Найти большие файлы') } 120 | Out-Null }
# Окно Windows «Удалить файл навсегда?» принадлежит самой программе
function Windows-Asks($want, $sec = 20) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    while ($t.Elapsed.TotalSeconds -lt $sec) {
        foreach ($w in [Fx.Win]::Tops()) { $h, $title, $p = $w -split "`t"; if ([int]$p -ne $script:App.Id -or [long]$h -eq [long]$script:App.MainWindowHandle) { continue }
            $bs = [Fx.Win]::Buttons([IntPtr][long]$h); $hit = $bs | ? { ($_ -split "`t")[1] -eq $want } | select -First 1
            if ($hit) { ShotScreen "вопрос-Windows-$($Results.Count)"; [void][Fx.Win]::PostMessage([IntPtr][long]($hit -split "`t")[0], 0xF5, 0, 0); return "[$title]" } }
        $script:M = Texts | ? { $_ -match '^(В корзине|Убрано|Файлы остались)' } | select -First 1; if ($script:M) { return }
        Start-Sleep -Milliseconds 300
    }
    ShotScreen "нет-вопроса-$($Results.Count)"; $null
}
function Try-Delete($f, $press, $want) {
    Press (InRow (Split-Path $f -Leaf) $CT::CheckBox); Start-Sleep 1; Press (Button 'Удалить *'); $q = Answer $press; $script:M = $null; $w = Windows-Asks $want; Idle 60 | Out-Null
    $m = if ($script:M) { $script:M } else { Texts | ? { $_ -match '^(В корзине|Убрано|Файлы остались)' } | select -First 1 }; [pscustomobject]@{ Q = $q; W = $w; M = $m }
}
$d = 'C:\Проба корзина'; Seed "$d\обычный.mkv"
Start-Fortochka
Check 'Обычный файл: итог «В корзине»' { Find $d; $n = & $count; $r = Try-Delete "$d\обычный.mkv" 'Переместить' 'No'; Must (-not (Test-Path "$d\обычный.mkv")) 'остался'; Must ((& $count) -eq $n + 1) 'в корзине нет'; Must (-not $r.W) 'Windows зачем-то спросила'; Must ($r.M -like 'В корзине: 1*') "итог: $($r.M)"; $r.M }
# Корзина меньше файла
$g = [regex]::Match((Get-Volume C).UniqueId, '\{.+?\}').Value; $k = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$g"; New-Item $k -Force | Out-Null; Set-ItemProperty $k MaxCapacity 50 -Type DWord; Set-ItemProperty $k NukeOnDelete 0 -Type DWord
Seed "$d\большой.mkv"; Start-Fortochka
Check 'Файл больше корзины: Windows спрашивает, отказ сохраняет файл' { Find $d; $r = Try-Delete "$d\большой.mkv" 'Переместить' 'No'; Must (Test-Path "$d\большой.mkv") "УДАЛЁН НАСОВСЕМ; вопрос Windows: $($r.W); итог: $($r.M)"; Must ($r.M -like 'Файлы остались*') "итог: $($r.M)"; "$($r.W) $($r.M)" }
Check 'Файл больше корзины: согласие удаляет, итог не говорит о корзине' { Find $d; $n = & $count; $r = Try-Delete "$d\большой.mkv" 'Переместить' 'Yes'; Must (-not (Test-Path "$d\большой.mkv")) "остался; $($r.W)"; Must ($r.W) 'Windows не спросила'; Must ((& $count) -eq $n) 'всё же в корзине'; Must ($r.M -like 'Убрано: 1*') "итог: $($r.M)"; "$($r.W) $($r.M)" }
# Корзина выключена: в свойствах корзины или политикой. Обещать корзину нельзя, удалять можно только после честного вопроса
$pol = 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
foreach ($c in @('в свойствах корзины', $k, 'NukeOnDelete'), @('политикой пользователя', "HKCU:\$pol", 'NoRecycleFiles'), @('политикой компьютера', "HKLM:\$pol", 'NoRecycleFiles')) {
    New-Item $c[1] -ErrorAction Ignore | Out-Null; Set-ItemProperty $k NukeOnDelete 0 -Type DWord; Set-ItemProperty $c[1] $c[2] 1 -Type DWord; $f = "$d\без корзины.mkv"; Seed $f; Start-Fortochka
    Check "Корзина выключена $($c[0]): честный вопрос" {
        Find $d; Press (InRow 'без корзины.mkv' $CT::CheckBox); Start-Sleep 1; Press (Button 'Удалить *'); $q = WaitFor 'вопрос' 10 { Dialog }; Shot "без-корзины-$($c[2])"; Must ('Удалить насовсем' -in $q.Buttons -and 'Переместить' -notin $q.Buttons) "обещает корзину: $($q.Text) [$($q.Buttons -join ', ')]"
        [void](Answer 'Отмена'); Idle 30 | Out-Null; Must (Test-Path $f) 'УДАЛЁН после «Отмена»'; $n = & $count; Press (Button 'Удалить *'); [void](Answer 'Удалить насовсем'); $script:M = $null; $w = Windows-Asks 'Yes'; Idle 60 | Out-Null
        Must (-not (Test-Path $f)) 'остался'; $m = $script:M; Must ($m -like 'Убрано: 1*') "итог: $m"; Must ((& $count) -eq $n) 'на самом деле попал в корзину'; "$($q.Text) >> Windows: «$w» >> $m"
    }
    Remove-ItemProperty $c[1] $c[2] -ErrorAction Ignore; Remove-Item "$d\без корзины.mkv" -ErrorAction Ignore
}
Remove-Item $k -Recurse
Seed "$d\снова.mkv"; Start-Fortochka
Check 'Корзина снова включена: лишнего предупреждения нет' { Find $d; $n = & $count; $r = Try-Delete "$d\снова.mkv" 'Переместить' 'No'; Must ((& $count) -eq $n + 1) 'в корзине нет'; Must ($r.M -like 'В корзине: 1*') "итог: $($r.M)"; "$($r.Q) >> $($r.M)" }
# Сетевой диск: корзины нет
New-Item -ItemType Directory -Force C:\СетьПроба | Out-Null; Seed 'C:\СетьПроба\сетевой.mkv'; $net = net use Z: '\\localhost\C$\СетьПроба' 2>&1; Start-Fortochka
Check 'Сетевой диск: предупреждаем, что насовсем' {
    if (-not (Test-Path Z:\)) { Skip "сетевой диск не подключился: $net" }
    Find 'Z:\'; $r = Try-Delete 'Z:\сетевой.mkv' 'Удалить насовсем' 'Yes'; Must (-not (Test-Path 'Z:\сетевой.mkv')) "остался; $($r.W); $($r.M)"; Must ($r.Q -match 'орзины (здесь )?нет') $r.Q; Must ($r.M -like 'Убрано: 1*') "итог: $($r.M)"; "$($r.Q) >> Windows: $($r.W) >> $($r.M)"
}
Finish
