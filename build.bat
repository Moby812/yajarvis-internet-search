@echo off
chcp 65001 >nul
cd /d "%~dp0"

echo ========================================
echo   YaJarvis Internet Search - Build
echo ========================================
echo.

if not exist dist mkdir dist

if not exist main.lua (
    echo ERROR: main.lua not found!
    pause
    exit /b 1
)

if not exist plugin.json (
    echo ERROR: plugin.json not found!
    pause
    exit /b 1
)

powershell -NoProfile -Command "Compress-Archive -Path 'main.lua','plugin.json' -DestinationPath 'dist\jarvis-plugin.zip' -Force"

if errorlevel 1 (
    echo.
    echo ERROR: Build failed!
    pause
    exit /b 1
)

echo.
echo ========================================
echo   BUILD SUCCESSFUL!
echo ========================================
echo.
echo Output: dist\jarvis-plugin.zip
echo.

pause