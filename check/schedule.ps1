# Очистка по расписанию: задача появляется, запускается настоящим Планировщиком, чистит и удаляется
. "$PSScriptRoot/lib.ps1"
$copy = "$env:ProgramFiles\Fortochka\Fortochka.exe"; $task = { Get-ScheduledTask -TaskPath '\Fortochka\' -ErrorAction Ignore }; $title = 'Очищать каждое воскресенье'
Start-Fortochka; Page 'Обслуживание'
Check 'До включения переключатель выключен' { Must (-not (IsOn (Switch-Of $title))) 'показывает «вкл», а задачи нет'; 'выключен' }
Check 'Включить расписание' {
    Press (Switch-Of $title); WaitFor 'переключатель' 60 { (InDialog) -or (Switch-Of $title).Current.IsEnabled } | Out-Null
    if (InDialog) { throw (Dialog).Text }; $t = & $task; Must $t 'задачи нет в Планировщике'; Must (Test-Path $copy) 'копии программы нет'; $i = $t | Get-ScheduledTaskInfo
    Must ($i.NextRunTime.DayOfWeek -eq 'Sunday') "следующий запуск $($i.NextRunTime)"; $acl = (Get-Acl $copy).Access | ? { $_.IdentityReference -match 'Users|Everyone' -and $_.FileSystemRights -match 'Write|Modify|FullControl' }; Must (-not $acl) 'копию может подменить обычный пользователь'
    "$($t.TaskName), права $($t.Principal.RunLevel), следующий запуск $($i.NextRunTime.ToString('dddd dd.MM HH:mm'))"
}
Check 'Планировщик запускает очистку' {
    $f = "$env:LOCALAPPDATA\CrashDumps\sched.dmp"; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; [IO.File]::WriteAllBytes($f, [byte[]]::new(1MB))
    & $task | Start-ScheduledTask; WaitFor 'конец задачи' 180 { -not (Test-Path $f) -and (& $task).State -eq 'Ready' } | Out-Null; $r = (& $task | Get-ScheduledTaskInfo).LastTaskResult; Must ($r -eq 0) "код $r"; 'мусор удалён, код 0'
}
Check 'После перезапуска программа видит расписание' { Start-Fortochka; Page 'Обслуживание'; Must (IsOn (Switch-Of $title)) 'показывает «выкл»'; Shot 'расписание'; 'включено' }
Check 'Выключить расписание' { Press (Switch-Of $title); WaitFor 'переключатель' 60 { (InDialog) -or (Switch-Of $title).Current.IsEnabled } | Out-Null; if (InDialog) { throw (Dialog).Text }; Must (-not (& $task)) 'задача осталась'; "задачи нет; копия программы осталась: $(Test-Path $copy)" }
Finish
