# Значки программ: появляются, не роняют программу, память и ресурсы Windows не растут при прокрутке. И снимки нового вида
. "$PSScriptRoot/lib.ps1"
Add-Type -Namespace Fx -Name Gui -MemberDefinition '[DllImport("user32.dll")] public static extern uint GetGuiResources(IntPtr p, uint kind); [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, int d, IntPtr e); [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int t, uint f); [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(long p); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);'
$un = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; $sys = "$env:windir\System32"
# Длинный список: 300 записей со всеми видами значков, в том числе испорченными
[IO.File]::WriteAllBytes('C:\битый.ico', [byte[]](1..200)); [IO.File]::WriteAllText('C:\пустой.exe', '')
$src = "$sys\shell32.dll,{0}", "$sys\imageres.dll,-{0}", "`"$sys\notepad.exe`",0", 'C:\битый.ico', 'C:\пустой.exe,0', 'C:\нет такого.exe', '\\нет-сервера\x\a.ico', "%SystemRoot%\System32\mspaint.exe", ''
0..299 | % { $k = "$un\FxIcon$_"; New-Item $k -Force | Out-Null; Set-ItemProperty $k DisplayName ("Значок {0:000}" -f $_); Set-ItemProperty $k UninstallString 'C:\Windows\notepad.exe'; Set-ItemProperty $k DisplayIcon ($src[$_ % $src.Count] -f $_) }
New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction Ignore | Out-Null
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | ? { Test-Path $_ } | select -First 1
@{ FxNotepad = 'C:\Windows\notepad.exe'; FxEdge = "`"$edge`" --x"; FxGone = 'C:\нет такого\a.exe'; Fx7z = '"C:\Program Files\7-Zip\7zFM.exe"' }.GetEnumerator() | % { Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' $_.Key $_.Value }
function Use { [GC]::Collect(); $script:App.Refresh(); $h = $script:App.Handle; [pscustomobject]@{ Mb = [int]($script:App.PrivateMemorySize64 / 1MB); Gdi = [Fx.Gui]::GetGuiResources($h, 0); User = [Fx.Gui]::GetGuiResources($h, 1); H = $script:App.HandleCount } }
# Колёсиком мыши, как человек: до конца списка и обратно
function First-Row { (All $CT::ListItem | % { $_.Current.Name } | ? { $_ -like 'Значок *' } | select -First 1) }
function Roll($times) {
    [void][Fx.Gui]::SetWindowPos($script:App.MainWindowHandle, [IntPtr](-1), 0, 0, 0, 0, 0x43); [void][Fx.Win]::SetForegroundWindow($script:App.MainWindowHandle)
    # На Windows 11 поверх может лежать чужое полноэкранное окно, колёсико достаётся ему
    $o = [uint32]0; [void][Fx.Gui]::GetWindowThreadProcessId([Fx.Gui]::WindowFromPoint((500L -shl 32) -bor 600L), [ref]$o); if ($o -ne $script:App.Id) { ShotScreen 'чужое-окно'; Say "под мышкой чужое окно: $((Get-Process -Id $o -ErrorAction Ignore).Name)" }
    [void][Fx.Gui]::SetCursorPos(600, 500); Start-Sleep -Milliseconds 300
    for ($i = 0; $i -lt $times; $i++) { foreach ($d in -1, 1) { foreach ($k in 1..60) { [Fx.Gui]::mouse_event(0x800, 0, 0, $d * 1200, 0); Start-Sleep -Milliseconds 40 }; if ($script:App.HasExited) { throw "программа закрылась, код $($script:App.ExitCode)" }; if ($d -eq -1) { $script:End = @(All $CT::ListItem | % { $_.Current.Name })[-1]; if ($i -eq 0) { Shot "конец-списка-$($Results.Count)" } } } }
}
Start-Fortochka
Check 'Автозагрузка' { Page 'Автозагрузка'; Start-Sleep 2; Shot 'значки-автозагрузка'; Must (Switch-Of 'FxGone') 'нет строки'; 'снимок' }
Check 'Что тормозит' { Page 'Программы'; WaitFor 'замер' 40 { Texts | ? { $_ -match '^процессор \d' } } | Out-Null; Start-Sleep 8; Shot 'значки-тормозит'; 'снимок' }
Check 'Установленные: длинный список и испорченные значки' {
    TabTo 'Установленные'; Start-Sleep 2; Shot 'значки-установленные'; $e = WaitFor 'поиск' 10 { All $CT::Edit | select -First 1 }; $v = $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern)
    $v.SetValue('Значок 0'); Start-Sleep 3; Shot 'значки-разные'; $v.SetValue(''); Start-Sleep 1; Roll 1; $n = Texts | ? { $_ -match '^\d+\sпрограмм' }; Must (-not $script:App.HasExited) 'программа закрылась'; Must ($script:End -like 'Значок 29*') "до конца не прокрутилось, внизу: $($script:End)"; "$n; внизу списка: $($script:End)"
}
Check 'Память при прокрутке не растёт' {
    Roll 3; Must ($script:End -like 'Значок 29*') 'прокрутка не работает'; $a = Use; Say "  после разогрева: $($a | ConvertTo-Json -Compress)"; $m = @(); foreach ($i in 1..4) { Roll 5; $u = Use; $m += $u; Say "  ещё 5 прокруток: $($u | ConvertTo-Json -Compress)" }; $z = $m[-1]
    Must ($z.Gdi - $a.Gdi -le 20 -and $z.User - $a.User -le 20) "объекты Windows: $($a.Gdi)/$($a.User) → $($z.Gdi)/$($z.User)"; Must ($z.H - $a.H -le 60) "дескрипторы: $($a.H) → $($z.H)"; Must ($z.Mb - $a.Mb -le 60) "память: $($a.Mb) → $($z.Mb) МБ"
    "память $($a.Mb) → $($z.Mb) МБ, GDI $($a.Gdi) → $($z.Gdi), USER $($a.User) → $($z.User), дескрипторы $($a.H) → $($z.H)"
}
Check 'Программу с значком в списке можно удалить: файл не занят' { Copy-Item "$sys\notepad.exe" 'C:\fx-icon.exe' -ErrorAction Ignore; Set-ItemProperty "$un\FxIcon0" DisplayIcon 'C:\fx-icon.exe'; Start-Fortochka; Page 'Программы'; TabTo 'Установленные'; Start-Sleep 1; $e = All $CT::Edit | select -First 1; $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue('Значок 000'); Start-Sleep 2; Remove-Item 'C:\fx-icon.exe' -Force; Must (-not (Test-Path 'C:\fx-icon.exe')) 'файл занят'; 'свободен' }
Check 'Тёмная тема и чистое окно' {
    Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' AppsUseLightTheme 0 -Type DWord; Start-Fortochka; Page 'Обзор'; Start-Sleep 3; Shot 'обзор-тёмный'; Page 'Программы'; TabTo 'Установленные'; Start-Sleep 2; Shot 'программы-тёмный'; Page 'История'; Start-Sleep 2; Shot 'история-тёмный'
    Page 'Обзор'; $b = All $CT::Button | ? { $_.Current.Name -like 'Очистить*' -and $_.Current.IsEnabled } | select -First 1; if ($b) { Act { Press $b } 180 | Out-Null }; Start-Sleep 5; Shot 'обзор-после-очистки'; 'снимки'
}
Finish
