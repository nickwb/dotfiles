@echo off
rem Runs chrome-debug-wsl.ps1 from this folder. Right-click and "Run as administrator".
rem Arguments pass through, e.g. chrome-debug-wsl.cmd -Remove
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0chrome-debug-wsl.ps1" %*
pause
