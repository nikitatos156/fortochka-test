# Общие функции: управляют окном «Форточки» так же, как экранный диктор, через UI Automation.
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type -Namespace Fx -Name Win -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int t, bool r);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, string l);
public delegate bool EnumProc(IntPtr h, IntPtr l);
[DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr h, int id);
[DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
static string Str(IntPtr h, bool cls) { var s = new System.Text.StringBuilder(300); if (cls) GetClassName(h, s, 300); else GetWindowText(h, s, 300); return s.ToString(); }
// окно \t название \t процесс
public static string[] Tops() { var r = new System.Collections.Generic.List<string>(); EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (IsWindowVisible(h)) r.Add(h + "\t" + Str(h, false) + "\t" + p); return true; }, IntPtr.Zero); return r.ToArray(); }
// кнопка \t надпись
public static string[] Buttons(IntPtr w) { var r = new System.Collections.Generic.List<string>(); EnumChildWindows(w, (h, l) => { if (IsWindowVisible(h) && IsWindowEnabled(h) && Str(h, true).Contains("Button")) r.Add(h + "\t" + Str(h, false).Replace("&", "")); return true; }, IntPtr.Zero); return r.ToArray(); }
public static IntPtr DialogOf(uint pid) { IntPtr r = IntPtr.Zero; EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); var s = new System.Text.StringBuilder(64); GetClassName(h, s, 64); if (p == pid && s.ToString() == "#32770" && IsWindowVisible(h)) { r = h; return false; } return true; }, IntPtr.Zero); return r; }
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
'@
[void][Fx.Win]::SetProcessDPIAware()
$AE = [Windows.Automation.AutomationElement]
$CT = [Windows.Automation.ControlType]
$Exe = (Resolve-Path "$PSScriptRoot/../app/Fortochka.exe").Path
$Out = "$PSScriptRoot/../out"; New-Item -ItemType Directory -Force $Out | Out-Null
$Data = "$env:LOCALAPPDATA\Fortochka"
$Results = [Collections.Generic.List[object]]::new()
$script:App = $null; $script:Win = $null

function Say($t) { Write-Host ("{0:HH:mm:ss} {1}" -f (Get-Date), $t) }
function Must($ok, $why) { if (-not $ok) { throw $why } }
class CannotTest : Exception { CannotTest([string]$m) : base($m) {} }
function Skip($why) { throw [CannotTest]::new($why) }

# Check 'название' { ...; 'что увидели' }
function Check($name, [scriptblock]$body) {
    try { $note = (& $body | Out-String).Trim(); $r = 'ok' }
    catch [CannotTest] { $note = $_.Exception.Message; $r = 'нельзя' }
    catch { $note = "$($_.Exception.Message) [строка $($_.InvocationInfo.ScriptLineNumber)]"; $r = 'FAIL'; try { Shot "FAIL-$($Results.Count)" } catch { } ; try { Close-Dialogs } catch { } }
    $Results.Add([pscustomobject]@{ r = $r; name = $name; note = $note })
    Say "@@ $r | $name | $note"
}
# Снимки кладём и в журнал: хранилище вложений GitHub доступно не отовсюду
function Emit-Shots {
    $enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | ? MimeType -eq 'image/jpeg'; $ep = [Drawing.Imaging.EncoderParameters]::new(1); $ep.Param[0] = [Drawing.Imaging.EncoderParameter]::new([Drawing.Imaging.Encoder]::Quality, [long]70)
    Write-Host '::group::Снимки'
    foreach ($f in Get-ChildItem $Out -Filter *.png | sort LastWriteTime | select -First 40) { $b = [Drawing.Bitmap]::new($f.FullName); $m = [IO.MemoryStream]::new(); $b.Save($m, $enc, $ep); $b.Dispose(); Write-Host "##IMG $($f.BaseName -replace ' ','_') $([Convert]::ToBase64String($m.ToArray()))" }
    Write-Host '::endgroup::'
}
function Finish {
    if ($script:App -and -not $script:App.HasExited) { $script:App.Kill() }
    Emit-Shots
    $md = "| Итог | Проверка | Что увидели |`n|---|---|---|`n" + (($Results | % { "| $($_.r) | $($_.name) | $($_.note -replace '\r?\n','<br>' -replace '\|','/') |" }) -join "`n")
    if ($env:GITHUB_STEP_SUMMARY) { $md | Out-File -Append -Encoding utf8 $env:GITHUB_STEP_SUMMARY }
    $md | Out-File -Encoding utf8 "$Out/results.md"
    if ($Results | ? r -eq 'FAIL') { exit 1 }
}

function Cond($type, $name) {
    $c = [Collections.Generic.List[object]]::new()
    if ($type) { $c.Add([Windows.Automation.PropertyCondition]::new($AE::ControlTypeProperty, $type)) }
    if ($name) { $c.Add([Windows.Automation.PropertyCondition]::new($AE::NameProperty, $name)) }
    if ($c.Count -eq 0) { return [Windows.Automation.Condition]::TrueCondition }
    if ($c.Count -eq 1) { return $c[0] }
    [Windows.Automation.AndCondition]::new([Windows.Automation.Condition[]]$c)
}
function All($type, $name, $root = $script:Win) { @($root.FindAll('Descendants', (Cond $type $name))) }
function One($type, $name, $root = $script:Win) { $root.FindFirst('Descendants', (Cond $type $name)) }
function Texts { @(All $CT::Text | % { try { $_.Current.Name } catch { } } | ? { $_ }) }
# Имена с wf: блок $wfBody видит переменные этой функции, обычные имена перекрыли бы его собственные
function WaitFor($wfWhat, $wfSec, [scriptblock]$wfBody) {
    $wfClock = [Diagnostics.Stopwatch]::StartNew()
    while ($wfClock.Elapsed.TotalSeconds -lt $wfSec) { try { $wfValue = & $wfBody; if ($wfValue) { return $wfValue } } catch [CannotTest] { throw } catch { } ; Start-Sleep -Milliseconds 250 }
    throw "не дождались за $wfSec с: $wfWhat"
}

function Start-Fortochka([string[]]$more = @()) {
    if ($script:App -and -not $script:App.HasExited) { $script:App.Kill(); $script:App.WaitForExit() }
    $script:App = Start-Process $Exe -ArgumentList (@('--software') + $more) -PassThru
    try { WaitFor 'окно программы' 120 { $script:App.Refresh(); $script:App.MainWindowHandle -ne 0 } | Out-Null }
    catch {
        $a = $script:App; Say "ОКНА НЕТ: вышла $($a.HasExited), код $(if ($a.HasExited) { $a.ExitCode }), процессор $(if (-not $a.HasExited) { "$($a.TotalProcessorTime.TotalSeconds) с, память $([int]($a.WorkingSet64 / 1MB)) МБ, потоков $($a.Threads.Count): $(($a.Threads | group WaitReason | % { "$($_.Name)=$($_.Count)" }) -join ' ')" })"
        Say "  окна: $([Fx.Win]::Tops() -join ' | ')"; Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 1, 2; StartTime = (Get-Date).AddMinutes(-5) } -ErrorAction Ignore | select -First 5 | % { Say "  журнал: $($_.ProviderName): $($_.Message)" }; Get-Process | sort CPU -Descending | select -First 6 | % { Say "  $($_.Name): $([int]$_.CPU) с" }; ShotScreen 'нет-окна'; Emit-Shots; throw
    }
    $script:Win = $AE::FromHandle($script:App.MainWindowHandle)
    [void][Fx.Win]::MoveWindow($script:App.MainWindowHandle, 0, 0, 1020, 730, $true)
    WaitFor 'разделы' 60 { (All $CT::ListItem).Count -ge 9 } | Out-Null
    Idle 300
}
function Shot($name) {
    $r = $script:Win.Current.BoundingRectangle
    $b = [Drawing.Bitmap]::new([int]$r.Width, [int]$r.Height); $g = [Drawing.Graphics]::FromImage($b)
    $dc = $g.GetHdc(); [void][Fx.Win]::PrintWindow($script:App.MainWindowHandle, $dc, 2); $g.ReleaseHdc($dc)
    $b.Save("$Out/$name.png"); $g.Dispose(); $b.Dispose()
}
function ShotScreen($name) {
    $s = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    $b = [Drawing.Bitmap]::new($s.Width, $s.Height); $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $b.Save("$Out/$name.png"); $g.Dispose(); $b.Dispose()
}

$DialogButtons = 'Понятно', 'Отмена', 'Удалить', 'Включить', 'Сбросить', 'Установить', 'Вернуть', 'Переместить'
# Пока открыт вопрос, раздел под ним выключен: первый пункт меню недоступен
function InDialog { $n = One $CT::ListItem; $n -and -not $n.Current.IsEnabled }
function Dialog {
    if (-not (InDialog)) { return $null }
    $w = [Windows.Automation.TreeWalker]::ControlViewWalker
    $on = @(All $CT::Button | ? { $_.Current.IsEnabled -and $_.Current.Name })
    # тексты вопроса стоят в дереве последними, после раздела
    $all = @(All $CT::Text); $first = @($all | ? { $_.Current.IsEnabled } | % { $_.Current.Name } | ? { $_ })
    [pscustomobject]@{ Text = ($first -join ' // '); Buttons = @($on | % { $_.Current.Name }) }
}
function Answer($button) {
    $b = WaitFor "кнопка «$button» в вопросе" 20 { if (InDialog) { All $CT::Button $button | ? { $_.Current.IsEnabled } | select -Last 1 } }
    $t = (Dialog).Text; Press $b; Start-Sleep -Milliseconds 400; $t
}
function Close-Dialogs { for ($i = 0; $i -lt 5 -and (InDialog); $i++) { $d = Dialog; $b = @('Понятно', 'Отмена', 'Оставить', 'Не устанавливать', 'Не закрывать' | ? { $_ -in $d.Buttons })[0]; if (-not $b) { $b = $d.Buttons[0] }; Say "закрываю вопрос: $($d.Text)"; [void](Answer $b) } }
# Полоски внутри строк списка и карточек дисков это не ход работы
function InList($e) { $w = [Windows.Automation.TreeWalker]::ControlViewWalker; for ($i = 0; $i -lt 4 -and $e; $i++) { $e = $w.GetParent($e); if ($e -and $e.Current.ControlType -in $CT::ListItem, $CT::Button) { return $true } }; $false }
# Список в эту секунду перестраивается: UI Automation может ответить ошибкой, это значит «ещё занято»
function Busy { try { (All $CT::ProgressBar | ? { -not $_.Current.IsOffscreen -and -not (InList $_) }).Count -gt 0 } catch { $true } }
# Ждёт конца работы. Возвращает текст вопроса, если программа что-то спросила
function Idle($sec = 60) {
    Start-Sleep -Milliseconds 500; $t = [Diagnostics.Stopwatch]::StartNew(); $calm = 0
    while ($calm -lt 2) {
        if ($t.Elapsed.TotalSeconds -gt $sec) { throw "работа не закончилась за $sec с; на экране: $((Texts | select -Last 4) -join ' / ')" }
        if (InDialog) { return (Dialog).Text }
        if (Busy) { $calm = 0 } else { $calm++ }
        Start-Sleep -Milliseconds 300
    }
}

# Нажимает, ждёт конца работы и возвращает новое на экране: сообщение внизу, вопрос или изменившиеся тексты
function Act([scriptblock]$press, $sec = 60, [switch]$Keep) {
    $old = Texts; & $press | Out-Null; $q = Idle $sec
    $new = @(Texts | ? { $_ -notin $old }); $r = if ($q) { "ВОПРОС: $q" } else { $new -join ' // ' }
    if ($q -and -not $Keep) { Close-Dialogs }
    $r
}
function Press($el) {
    $p = $null
    if ($el.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$p)) { $p.Invoke(); return }
    if ($el.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$p)) { $p.Toggle(); return }
    if ($el.TryGetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern, [ref]$p)) { $p.Select(); return }
    # обычные кнопки Windows без UI Automation: BM_CLICK
    if ($el.Current.NativeWindowHandle) { [void][Fx.Win]::PostMessage([IntPtr]$el.Current.NativeWindowHandle, 0xF5, 0, 0); return }
    throw "на «$($el.Current.Name)» нельзя нажать"
}
function Page($name) {
    $i = WaitFor "раздел «$name»" 10 { All $CT::ListItem | ? { $_.Current.Name -eq $name -or (One $CT::Text $name $_) } | select -First 1 }
    Press $i; Idle 120 | Out-Null
}
function TabTo($name) { Press (WaitFor "вкладка «$name»" 10 { All $CT::TabItem | ? { $_.Current.Name -eq $name -or (One $CT::Text $name $_) } | select -First 1 }); Start-Sleep -Milliseconds 400 }
function Button($name) { WaitFor "кнопка «$name»" 15 { All $CT::Button | ? { $_.Current.Name -like $name -and $_.Current.IsEnabled } | select -First 1 } }
# Кнопка или переключатель в той же строке, что и текст
function InRow($text, $type, $name) {
    WaitFor "«$text»" 15 {
        $t = All $CT::Text | ? { $_.Current.Name -like $text } | select -Last 1; if (-not $t) { return }
        $y = $t.Current.BoundingRectangle; $mid = $y.Top + $y.Height / 2
        All $type | ? { -not $name -or $_.Current.Name -like "$name*" } | ? { $b = $_.Current.BoundingRectangle; $b.Top -lt $mid + 28 -and $b.Bottom -gt $mid - 28 } |
            sort { $b = $_.Current.BoundingRectangle; [math]::Abs($b.Top + $b.Height / 2 - $mid) } | select -First 1
    }
}
function Switch-Of($title) { WaitFor "переключатель «$title»" 15 { @($AE::RawViewCondition) | Out-Null; All $null $title | ? { $p = $null; $_.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$p) } | select -First 1 } }
function IsOn($sw) { $sw.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On' }
# Клавиша прямо окну программы: настоящую может забрать чужое окно
function Key($vk) { foreach ($m in 0x100, 0x101) { [void][Fx.Win]::PostMessage($script:App.MainWindowHandle, $m, [IntPtr]$vk, [IntPtr]$(if ($m -eq 0x100) { 1L } else { 0xC0000001L })); Start-Sleep -Milliseconds 60 } }
# Второй диск: файл VHD, который Windows подключает как настоящий
function Add-Disk($letter, $mb = 600) {
    $f = "C:\fx-$letter.vhd"; $s = "create vdisk file=$f maximum=$mb type=expandable`r`nselect vdisk file=$f`r`nattach vdisk`r`ncreate partition primary`r`nformat fs=ntfs label=Proba quick`r`nassign letter=$letter"
    [IO.File]::WriteAllText('C:\fx-dp.txt', $s); $o = diskpart /s C:\fx-dp.txt | Out-String; WaitFor "диск $letter" 40 { Test-Path "${letter}:\" } | Out-Null; Say "  подключён диск $letter"
}
function Remove-Disk($letter) { [IO.File]::WriteAllText('C:\fx-dp.txt', "select vdisk file=C:\fx-$letter.vhd`r`ndetach vdisk"); diskpart /s C:\fx-dp.txt | Out-Null; WaitFor "отключение диска $letter" 40 { -not (Test-Path "${letter}:\") } | Out-Null }
function Free-Letter { 'R', 'S', 'T', 'V' | ? { -not (Test-Path "${_}:\") } | select -First 1 }
function Journal { if (Test-Path "$Data\journal.jsonl") { Get-Content "$Data\journal.jsonl" -Encoding utf8 | % { $_ | ConvertFrom-Json } } }

# Раскрывает сворачиваемый блок
function Expand($title) {
    $e = WaitFor "блок «$title»" 10 { All $null | ? { $_.Current.Name -like $title } | ? { $p = $null; $_.TryGetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$p) -or $_.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$p) } | select -First 1 }
    $p = $null; if ($e.TryGetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$p)) { $p.Expand() } else { Press $e }; Start-Sleep 1
}
# Учебная программа для проверок: грузит процессор, память или диск и открывает нужное число окон
function New-Probe {
    $exe = 'C:\Проба\FxLoad.exe'; if (Test-Path $exe) { return $exe }; New-Item -ItemType Directory -Force (Split-Path $exe) | Out-Null
    $cs = "$env:TEMP\fxload.cs"; [IO.File]::WriteAllText($cs, @'
using System; using System.IO; using System.Reflection; using System.Threading; using System.Windows.Forms;
[assembly: AssemblyTitle("Проба нагрузки")]
static class P {
  static byte[] keep; static long sum;
  [STAThread] static void Main(string[] a) { // cpu=2 mem=1500 disk=1 win=2 refuse=1
    int cpu = 0, mem = 0, disk = 0, win = 1, refuse = 0;
    foreach (var x in a) { var p = x.Split('='); if (p.Length < 2) continue; int v; int.TryParse(p[1], out v); if (p[0]=="cpu") cpu=v; if (p[0]=="mem") mem=v; if (p[0]=="disk") disk=v; if (p[0]=="win") win=v; if (p[0]=="refuse") refuse=v; }
    for (int i = 0; i < cpu; i++) new Thread(() => { double d = 1; while (true) d = Math.Sqrt(d + 1); }) { IsBackground = true }.Start();
    if (mem > 0) { keep = new byte[mem * 1048576L]; var r = new Random(1); for (long i = 0; i < keep.LongLength; i += 512) keep[i] = (byte)r.Next(1, 255); new Thread(() => { while (true) { for (long i = 0; i < keep.LongLength; i += 4096) sum += keep[i]; Thread.Sleep(1500); } }) { IsBackground = true }.Start(); }
    if (disk > 0) new Thread(() => { var b = new byte[4 << 20]; new Random(2).NextBytes(b); var f = Path.Combine(Path.GetDirectoryName(Application.ExecutablePath), "disk.bin"); using (var s = new FileStream(f, FileMode.Create, FileAccess.ReadWrite, FileShare.None, 4096, FileOptions.WriteThrough)) while (true) { s.Write(b, 0, b.Length); if (s.Position > 1L << 30) s.Position = 0; } }) { IsBackground = true }.Start();
    int open = win; for (int i = 1; i <= win; i++) { var f = new Form { Text = "Проба " + i, Width = 260, Height = 120, StartPosition = FormStartPosition.Manual, Left = 700, Top = 100 * i }; f.FormClosing += (o, e) => { if (refuse > 0) e.Cancel = true; }; f.FormClosed += (o, e) => { if (--open == 0) Application.Exit(); }; f.Show(); }
    Application.Run();
  }
}
'@, [Text.UTF8Encoding]::new($true))
    $m = & "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 "/out:$exe" $cs 2>&1; Must (Test-Path $exe) "учебная программа не собралась: $m"; $exe
}
# Просит окно закрыться, как крестик
function Close-Window($h) { [void][Fx.Win]::PostMessage([IntPtr]$h, 0x10, 0, 0) }
# Чужие окна: нажимает кнопки деинсталлятора, пока «Форточка» ждёт. $yes: что нажимать; $before: окна, открытые раньше
function Drive-Uninstaller([string[]]$yes, [string[]]$before, $sec = 150) {
    $t = [Diagnostics.Stopwatch]::StartNew(); $log = @(); $calm = 0; $seen = @()
    while ($t.Elapsed.TotalSeconds -lt $sec -and $calm -lt 4) {
        foreach ($w in [Fx.Win]::Tops()) {
            $h, $title, $owner = $w -split "`t"; if ($h -in $before -or [int]$owner -eq $script:App.Id) { continue }
            $bs = [Fx.Win]::Buttons([IntPtr][long]$h); $line = "[$title] " + (($bs | % { ($_ -split "`t")[1] }) -join ', '); if ($bs -and $line -notin $seen) { $seen += $line; ShotScreen "окно-$($Results.Count)-$($seen.Count)" }
            $hit = $yes | % { $n = $_; $bs | ? { ($_ -split "`t")[1] -eq $n } } | select -First 1
            if ($hit) { $bh, $bn = $hit -split "`t"; $log += $bn; [void][Fx.Win]::PostMessage([IntPtr][long]$bh, 0xF5, 0, 0); Start-Sleep -Milliseconds 1200; break }
        }
        if (InDialog) { break }
        if (Busy) { $calm = 0 } else { $calm++ }
        Start-Sleep -Milliseconds 400
    }
    if ($calm -lt 4 -and -not (InDialog)) {
        ShotScreen "завис-$($Results.Count)"; foreach ($w in [Fx.Win]::Tops()) { $h, $title, $owner = $w -split "`t"; if ($h -notin $before -and [int]$owner -ne $script:App.Id) { Stop-Process -Id ([int]$owner) -Force -ErrorAction Ignore } }
        throw "деинсталлятор не закончил за $sec с; окна: $($seen -join ' | '); нажато: $($log -join ' > ')"
    }
    $log -join ' > '
}
# Стандартное окно Windows «Выбор папки»
function Pick-Folder($path) {
    $d = WaitFor 'окно выбора папки' 30 { $h = [Fx.Win]::DialogOf($script:App.Id); if ($h -ne 0 -and [Fx.Win]::GetDlgItem($h, 1152) -ne 0) { $h } }
    Start-Sleep 2; [void][Fx.Win]::SendMessage([Fx.Win]::GetDlgItem($d, 1152), 0xC, 0, $path); Start-Sleep -Milliseconds 400; ShotScreen "выбор-папки-$($Results.Count)"
    [void][Fx.Win]::PostMessage([Fx.Win]::GetDlgItem($d, 1), 0xF5, 0, 0)
    WaitFor 'закрытие окна выбора' 15 { [Fx.Win]::DialogOf($script:App.Id) -eq 0 } | Out-Null
}
# Точный режим запуска службы, как его видит сам диспетчер служб
function Svc($n) {
    $k = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$n" -ErrorAction Ignore; if (-not $k) { return 'нет' }
    $m = @{ 2 = 'авто'; 3 = 'вручную'; 4 = 'отключена' }[[int]$k.Start]; if ($k.Start -eq 2 -and $k.DelayedAutostart -eq 1) { $m = 'авто с задержкой' }
    "$m, $((Get-Service $n).Status)"
}
