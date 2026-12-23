# Делит mp3-файлы на части по тишине. Запускается из YoutubeLoad.silence.bat,
# который передаёт настройки через переменные окружения.
# Части сохраняются в папку с именем исходного файла, сам файл не изменяется.
# Если задана PROBE_FILE (FindPauses.bat), ничего не режет, а показывает,
# сколько частей получится при разных настройках.

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
# Точка как десятичный разделитель при любых региональных настройках Windows
$inv = [Globalization.CultureInfo]::InvariantCulture

function Read-Number([string]$Name) {
    $text = [Environment]::GetEnvironmentVariable($Name)
    $value = 0.0
    if (-not [double]::TryParse($text, [Globalization.NumberStyles]::Float, $inv, [ref]$value)) {
        throw "Неверное значение ${Name}: '$text' (дробную часть пишите через точку)"
    }
    return $value
}

function Format-Number([double]$Value) { return $Value.ToString('0.###', $inv) }

function Get-Duration([string]$Path) {
    $text = & ffprobe -v error -show_entries format=duration -of csv=p=0 $Path
    $duration = 0.0
    if ($LASTEXITCODE -ne 0 -or
        -not [double]::TryParse("$text".Trim(), [Globalization.NumberStyles]::Float, $inv, [ref]$duration)) {
        throw 'ffprobe не смог определить длительность'
    }
    return $duration
}

# Возвращает паузы (Start, End) в секундах
function Get-Silence([string]$Path, [double]$Duration) {
    $filter = 'silencedetect=noise={0}dB:d={1},ametadata=mode=print:file=-' -f `
        (Format-Number $silenceDb), (Format-Number $silenceSec)
    $lines = & ffmpeg -nostdin -v error -i $Path -map 0:a:0 -af $filter -f null -
    if ($LASTEXITCODE -ne 0) { throw 'ffmpeg не смог прочитать файл' }

    $start = $null
    foreach ($line in $lines) {
        if ($line -match '^lavfi\.silence_start=(.+)$') {
            $start = [Math]::Max(0.0, [double]::Parse($Matches[1], $inv))
        } elseif ($line -match '^lavfi\.silence_end=(.+)$' -and $null -ne $start) {
            [pscustomobject]@{ Start = $start; End = [double]::Parse($Matches[1], $inv) }
            $start = $null
        }
    }
    # Тишина до самого конца файла
    if ($null -ne $start) { [pscustomobject]@{ Start = $start; End = $Duration } }
}

# Превращает паузы в список частей (Start, End). Слишком короткие части
# присоединяются к соседним.
function Get-Parts($Silences, [double]$Duration) {
    $pad = [Math]::Min(0.2, $silenceSec / 2)   # запас, чтобы не срезать затухание
    $parts = New-Object System.Collections.ArrayList
    $start = 0.0
    $end = $Duration
    foreach ($s in $Silences) {
        if ($s.Start -le 0.05) { $start = [Math]::Max(0.0, $s.End - $pad); continue }
        if ($s.End -ge $Duration - 0.1) { $end = [Math]::Min($Duration, $s.Start + $pad); break }
        $cut = $s.Start + $pad
        if ($cut - $start -lt $minPartSec) { continue }
        [void]$parts.Add([pscustomobject]@{ Start = $start; End = $cut })
        $start = $s.End - $pad
    }
    if ($parts.Count -gt 0 -and $end - $start -lt $minPartSec) {
        $parts[$parts.Count - 1].End = $end
    } else {
        [void]$parts.Add([pscustomobject]@{ Start = $start; End = $end })
    }
    return , $parts
}

function Split-File([string]$Path) {
    $file = Get-Item -LiteralPath $Path
    # Windows не допускает точку или пробел в конце имени папки
    $name = $file.BaseName.TrimEnd('.', ' ')
    if (-not $name) { $name = 'audio' }
    $target = Join-Path $file.DirectoryName $name
    Write-Host "[INFO] $($file.Name)"

    if (Test-Path -LiteralPath $target) {
        Write-Host '       Папка с частями уже есть, пропускаю. Чтобы разделить заново, удалите её.'
        return
    }

    $duration = Get-Duration $file.FullName

    $parts = Get-Parts @(Get-Silence $file.FullName $duration) $duration
    if ($parts.Count -lt 2) {
        Write-Host '       Подходящих пауз не найдено, файл оставлен целым.'
        return
    }

    # Сначала во временную папку, чтобы прерванный запуск не выглядел готовым
    $temp = "$target.tmp"
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
    [void][IO.Directory]::CreateDirectory($temp)
    $digits = [Math]::Max(2, "$($parts.Count)".Length)
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $number = "$($i + 1)".PadLeft($digits, '0')
        $out = Join-Path $temp "$number - $name.mp3"
        $length = $parts[$i].End - $parts[$i].Start
        # -c copy: без перекодирования, качество не теряется
        & ffmpeg -nostdin -v error -ss (Format-Number $parts[$i].Start) -i $file.FullName `
            -t (Format-Number $length) -map 0:a:0 -c copy $out
        if ($LASTEXITCODE -ne 0) { throw "ffmpeg не смог сохранить часть $number" }
    }
    [IO.Directory]::Move($temp, $target)
    Write-Host "       Частей: $($parts.Count), папка: $target"
}

try {
    $minPartSec = Read-Number 'MIN_PART_SEC'
    foreach ($tool in 'ffmpeg', 'ffprobe') {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Не найдена программа $tool" }
    }
    if ($env:PROBE_FILE) {
        $file = Get-Item -LiteralPath $env:PROBE_FILE
        $duration = Get-Duration $file.FullName
        $lengths = 0.3, 0.5, 1.0, 2.0
        Write-Host "[INFO] $($file.Name)"
        Write-Host "       Число частей (минимум $(Format-Number $minPartSec) с каждая):"
        Write-Host ''
        Write-Host ('SILENCE_DB \ SILENCE_SEC' + -join ($lengths | ForEach-Object { $_.ToString('0.0', $inv).PadLeft(7) }))
        foreach ($silenceDb in -50, -45, -40, -35, -30, -25) {
            # Один проход на порог: более длинные паузы отбираются из найденных
            $silenceSec = $lengths[0]
            $found = @(Get-Silence $file.FullName $duration)
            $row = "$silenceDb".PadLeft(24)
            foreach ($silenceSec in $lengths) {
                $long = @($found | Where-Object { $_.End - $_.Start -ge $silenceSec })
                $row += "$((Get-Parts $long $duration).Count)".PadLeft(7)
            }
            Write-Host $row
        }
        exit 0
    }

    $silenceDb = Read-Number 'SILENCE_DB'
    $silenceSec = Read-Number 'SILENCE_SEC'
    if (-not $env:SPLIT_LIST -or -not (Test-Path -LiteralPath $env:SPLIT_LIST)) {
        throw 'Нет скачанных файлов для разделения'
    }
    $paths = @(Get-Content -LiteralPath $env:SPLIT_LIST -Encoding UTF8 | Where-Object { $_ } | Select-Object -Unique)
} catch {
    Write-Host "[ERROR] $($_.Exception.Message)"
    exit 1
}

$failed = 0
foreach ($path in $paths) {
    try { Split-File $path }
    catch {
        Write-Host "[ERROR] ${path}: $($_.Exception.Message)"
        $failed++
    }
}
if ($failed) { exit 1 }
exit 0
