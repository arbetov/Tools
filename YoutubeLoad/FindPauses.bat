@echo off
chcp 65001 > nul
title Finding pauses
setlocal

REM Перетащите mp3-файл на этот файл: он покажет, сколько частей получится
REM при разных SILENCE_DB и SILENCE_SEC. Ничего не скачивает и не режет.

REM Минимальная длина одной части в секундах (как в YoutubeLoad.silence.bat)
set "MIN_PART_SEC=30"
set "PROBE_FILE=%~1"

if not defined PROBE_FILE (
    echo [ERROR] Перетащите mp3-файл на FindPauses.bat
    pause
    exit /b 1
)

echo [INFO] Длинная запись может проверяться несколько минут...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0SplitBySilence.ps1"
echo.
echo Впишите подходящие значения в начало YoutubeLoad.silence.bat,
echo удалите старую папку с частями и запустите его снова.
pause
