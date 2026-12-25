# Место на диске: большие файлы и копии
. "$PSScriptRoot/lib.ps1"
$d = "$env:USERPROFILE\Documents\Проба"; New-Item -ItemType Directory -Force "$d\копии" | Out-Null
$rnd = [byte[]]::new(3MB); [Random]::new(1).NextBytes($rnd); [IO.File]::WriteAllBytes("$d\фото.jpg", $rnd); Copy-Item "$d\фото.jpg" "$d\копии\фото (1).jpg"; (Get-Item "$d\фото.jpg").LastWriteTime = (Get-Date).AddDays(-9)
$rnd[-1] = $rnd[-1] -bxor 1; [IO.File]::WriteAllBytes("$d\почти такое же.jpg", $rnd); [IO.File]::WriteAllBytes("$d\фильм.mkv", [byte[]]::new(150MB))
$bin = { (New-Object -ComObject Shell.Application).Namespace(10).Items().Count }
Start-Fortochka; Page 'Место на диске'; TabTo 'Большие файлы'
Check 'Выбор папки через окно Windows' { Press (Button 'Выбрать папку'); Pick-Folder $d; WaitFor 'папка' 10 { Texts | ? { $_ -like "*$d*" } } | Out-Null; Shot 'папка'; $d }
Check 'Большой файл: найти и отправить в корзину' {
    $m = Act { Press (Button 'Найти большие файлы') } 120; Must (Texts | ? { $_ -eq 'фильм.mkv' }) "не найден: $m"; $n = & $bin
    Press (InRow 'фильм.mkv' $CT::CheckBox); Start-Sleep 1; Press (Button 'Удалить *'); $q = Answer 'Переместить'; $e = Idle 60; Must (-not (Test-Path "$d\фильм.mkv")) "остался; $e"; Must ((& $bin) -eq $n + 1) 'в корзине файла нет'; $q
}
Check 'Копии: удаляется только отмеченная' {
    TabTo 'Одинаковые файлы'; $m = Act { Press (Button 'Найти копии') } 120; Shot 'копии'; Must (-not (Texts | ? { $_ -eq 'почти такое же.jpg' })) 'разные файлы названы копиями'
    Press (Button 'Отметить копии'); Start-Sleep 1; Press (Button 'Удалить *'); $q = Answer 'Переместить'; $e = Idle 60
    Must (Test-Path "$d\фото.jpg") 'УДАЛЁН исходный файл'; Must (-not (Test-Path "$d\копии\фото (1).jpg")) "копия осталась; $e"; Must (Test-Path "$d\почти такое же.jpg") 'УДАЛЁН другой файл'; "$m; $q"
}
Check 'В папке Windows искать не даёт' { Press (Button 'Выбрать папку'); Pick-Folder 'C:\Windows'; $m = Act { Press (Button 'Найти копии') } 120; Must ($m -like 'ВОПРОС*' -or (Texts | ? { $_ -like '*Windows*не*' })) "сообщение: $m"; $m }
Finish
