@echo off
chcp 65001 > nul
title Downloading Audio with yt-dlp
setlocal

REM ================= Настройки =================
REM Папка, куда сохранять результат ("." = текущая папка)
set "OUT_DIR=."
REM Порог тишины в дБ: всё, что тише, считается тишиной (-50 строже, -30 мягче)
set "SILENCE_DB=-40"
REM Минимальная длительность паузы в секундах
set "SILENCE_SEC=1.0"
REM Минимальная длина одной части в секундах
set "MIN_PART_SEC=30"
REM =============================================

echo [INFO] Проверка и обновление yt-dlp...
yt-dlp -U
echo.

REM Без Deno yt-dlp может не увидеть часть форматов YouTube
where deno > nul 2> nul
if errorlevel 1 (
    echo [WARNING] Deno не найден. Если YouTube не отдаёт звук, установите его и откройте окно заново:
    echo           winget install DenoLand.Deno
    echo.
)

if not exist "links.txt" (
    echo [ERROR] Файл links.txt не найден!
    pause
    exit /b 1
)
if not exist "%~dp0SplitBySilence.ps1" (
    echo [ERROR] Файл SplitBySilence.ps1 не найден! Он должен лежать рядом с этим файлом.
    pause
    exit /b 1
)

echo ===================================================
echo   Запуск скачивания и разделения по тишине
echo ===================================================
echo.

REM Сюда yt-dlp запишет пути готовых mp3-файлов
set "SPLIT_LIST=%TEMP%\YoutubeLoad_%RANDOM%%RANDOM%.txt"

yt-dlp -a links.txt ^
  -x --audio-format mp3 --audio-quality 0 ^
  --no-overwrites ^
  --print-to-file after_move:filepath "%SPLIT_LIST%" ^
  -P "%OUT_DIR%" ^
  -o "%%(title)s.%%(ext)s"

echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0SplitBySilence.ps1"
set "SPLIT_RESULT=%ERRORLEVEL%"
if exist "%SPLIT_LIST%" del "%SPLIT_LIST%"

echo.
echo ===================================================
if "%SPLIT_RESULT%"=="0" (
    echo   Готово!
) else (
    echo   Завершено с ошибками, смотрите сообщения выше.
)
echo ===================================================
pause
