@echo off
rem Builds Osprey from this clone. Windows asks for administrator rights only while build tools still need installing.
powershell.exe -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0Build-Osprey.ps1" %*
