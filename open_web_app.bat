@echo off
rem Opens the SignSwipe web build in the browser. Double-click this file.
rem Flutter web apps cannot run from file://, so a small local server is used.
cd /d "%~dp0"
if not exist "build\web\index.html" (
  echo build\web was not found. Build it first with:  flutter build web
  pause
  exit /b 1
)
where node >/dev/null 2>nul
if errorlevel 1 (
  echo Node.js is needed to run the local server: https://nodejs.org
  pause
  exit /b 1
)
echo SignSwipe: http://localhost:8765
echo Close this window to stop the app.
start "" cmd /c "timeout /t 2 >/dev/null & start http://localhost:8765"
node tool\serve_web.mjs 8765
