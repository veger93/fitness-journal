<#
  Ставит задачу планировщика Windows «Vegas backup» — запускает backup-pull.ps1:
  - каждый день (или раз в -DaysInterval дней) в -At (по умолчанию 12:15 — компьютер точно включён);
  - и при каждом входе в Windows — если в назначенное время компьютер был выключен, копия догонится
    (лишний запуск ничего не делает: копия за сегодня уже есть — пропуск).
  Задача работает от вашего пользователя и только пока вы вошли в систему — пароль Windows не хранится.
  Запуск (один раз):  powershell -ExecutionPolicy Bypass -File install-backup-task.ps1
  Убрать задачу:      Unregister-ScheduledTask -TaskName 'Vegas backup' -Confirm:$false
#>
param(
  [int]$DaysInterval = 1,
  [string]$At = '12:15'
)

$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'backup-pull.ps1'

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
  -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
$triggers = @(
  (New-ScheduledTaskTrigger -Daily -DaysInterval $DaysInterval -At $At),
  (New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME")
)
# StartWhenAvailable — пропустили время (компьютер спал) — запустить, как только сможем
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfNetworkAvailable `
  -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 15)

Register-ScheduledTask -TaskName 'Vegas backup' -Action $action -Trigger $triggers -Settings $settings `
  -Description 'Копия базы Vegas с сервера в папку backups (deploy/windows/backup-pull.ps1)' -Force | Out-Null

Write-Host "Задача 'Vegas backup' поставлена: раз в $DaysInterval дн. в $At и при входе в Windows."
Write-Host "Проверить сейчас: Start-ScheduledTask -TaskName 'Vegas backup'  (результат — в папке backups)"
