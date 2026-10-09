@echo off
rem Opens the SignSwipe web build in the browser. Double-click this file.
rem Flutter web apps cannot run from file://, so the local SignSwipe server
rem (app + community) is used. Its data is kept in serverdata.
cd /d "%~dp0"
if not exist "build\web\index.html" (
  echo build\web was not found. Build it first with:  flutter build web
  pause
  exit /b 1
)
where node >nul 2>nul
if errorlevel 1 (
  echo Node.js is needed to run the local server: https://nodejs.org
  pause
  exit /b 1
)
echo SignSwipe: http://localhost:8765
echo Close this window to stop the app.
start "" cmd /c "timeout /t 2 >nul & start http://localhost:8765"
node server\community_server.mjs 8765
