@echo off
chcp 65001 >nul
cd /d "%~dp0"
python --version >nul 2>&1
if not errorlevel 1 goto serve
start "" "%~dp0index.html"
goto end
:serve
echo.
echo ==================================================================
echo   DERIN KUYU - Pixel Art SRT Magaracilik Oyunu
echo   Yerel sunucu baslatildi: http://127.0.0.1:8765
echo   Tarayici 1 saniye icinde otomatik acilacak...
echo   Oyunu bitirdiginizde bu pencereyi kapatabilirsiniz.
echo ==================================================================
echo.
start "" /b cmd /c "timeout /t 1 /nobreak >nul && start "" http://127.0.0.1:8765"
python -m http.server 8765 --bind 127.0.0.1
:end
