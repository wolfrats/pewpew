@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0generate_certs.ps1" %*
exit /b %ERRORLEVEL%
