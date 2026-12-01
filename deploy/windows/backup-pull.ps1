<#
  Резервная копия базы Vegas с сервера на этот компьютер (Windows, PowerShell 5.1+).
  Запускается планировщиком Windows (install-backup-task.ps1); можно и руками:
    powershell -ExecutionPolicy Bypass -File backup-pull.ps1

  Как работает: ssh с отдельным ключом vegas_backup -> на сервере срабатывает зашитая в ключ команда
  deploy/backup-send.sh -> она отдаёт сжатую копию базы -> сохраняем в папку backups рядом с репозиторием.
  Копия за сегодня уже есть — ничего не делаем (задачу можно запускать сколько угодно раз).
  Храним последние $Keep копий. Ошибка -> файл «!ОШИБКА-БЭКАПА.txt» в папке копий (его видно сразу) + журнал.
#>
param(
  [string]$Server = 'root@vegas-fit.ru',
  [string]$Key = (Join-Path $env:USERPROFILE '.ssh\vegas_backup'),
  # папка копий — рядом с репозиторием, НЕ внутри него (копия базы не должна попасть в git)
  [string]$LocalDir = (Join-Path $PSScriptRoot '..\..\..\backups'),
  [int]$Keep = 30
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $LocalDir | Out-Null
$LocalDir = (Resolve-Path $LocalDir).Path
$log = Join-Path $LocalDir 'backup.log'
$alarm = Join-Path $LocalDir '!ОШИБКА-БЭКАПА.txt'

function Write-Log([string]$text) {
  $line = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $text
  Add-Content -Path $log -Value $line -Encoding UTF8
  Write-Host $line
}

$date = Get-Date -Format 'yyyy-MM-dd'
$target = Join-Path $LocalDir "vegas-$date.sql.gz"
$part = "$target.part"

try {
  if ((Test-Path $target) -and (Get-Item $target).Length -gt 0) {
    Write-Log "копия за $date уже есть — пропускаю"
    exit 0
  }

  # cmd /c и ">" — потому что PowerShell 5.1 портит двоичные данные при перенаправлении вывода, cmd — нет.
  # BatchMode: никогда не спрашивать пароль (запуск без человека); accept-new: ключ сервера запоминаем при первом
  # подключении, а если он потом сменится (подмена сервера) — отказ.
  $ssh = "ssh -i `"$Key`" -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=20 " +
         "-o ServerAliveInterval=15 $Server > `"$part`""
  cmd /c $ssh
  if ($LASTEXITCODE -ne 0) { throw "ssh завершился с кодом $LASTEXITCODE (нет сети, сервер недоступен или ключ не принят)" }

  # проверка: файл не пустой и это целый gzip (распаковываем «вхолостую» до конца)
  $size = (Get-Item $part).Length
  if ($size -lt 1024) { throw "копия подозрительно маленькая: $size байт" }
  $in = [IO.File]::OpenRead($part)
  try {
    $gz = New-Object IO.Compression.GZipStream($in, [IO.Compression.CompressionMode]::Decompress)
    $buffer = New-Object byte[] 65536
    $total = 0
    while (($n = $gz.Read($buffer, 0, $buffer.Length)) -gt 0) { $total += $n }
  } finally { $in.Dispose() }
  if ($total -lt 1024) { throw "внутри копии почти ничего нет: $total байт" }

  Move-Item -Force $part $target
  Write-Log ("готово: {0} ({1:N0} КБ, в распакованном виде {2:N0} КБ)" -f (Split-Path $target -Leaf), ($size / 1KB), ($total / 1KB))

  # старые копии: оставляем $Keep последних
  Get-ChildItem $LocalDir -Filter 'vegas-*.sql.gz' | Sort-Object Name -Descending | Select-Object -Skip $Keep |
    ForEach-Object { Remove-Item $_.FullName; Write-Log "удалена старая копия $($_.Name)" }

  if (Test-Path $alarm) { Remove-Item $alarm }
  exit 0
}
catch {
  if (Test-Path $part) { Remove-Item $part -ErrorAction SilentlyContinue }
  Write-Log "ОШИБКА: $($_.Exception.Message)"
  Set-Content -Path $alarm -Encoding UTF8 -Value @(
    "Последняя попытка резервного копирования не удалась: $(Get-Date -Format 'dd.MM.yyyy HH:mm')",
    $_.Exception.Message,
    'Подробности — backup.log в этой же папке. Файл исчезнет сам после первой удачной копии.'
  )
  exit 1
}
