@echo off
setlocal

rem Package SYNC_StepScene and update the catalog hash.
rem Copyright (c) 2026 VRAMwiz / SPDX-License-Identifier: GPL-3.0-only
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0make_release_zip.ps1" %*
set "packageExitCode=%errorlevel%"
exit /b %packageExitCode%
