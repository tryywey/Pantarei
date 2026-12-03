@echo off
title Pantarei
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Pantarei.ps1" %*
if errorlevel 1 pause
