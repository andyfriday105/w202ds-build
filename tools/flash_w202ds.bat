@echo off
setlocal EnableExtensions EnableDelayedExpansion
REM ============================================================
REM  W202DS fastboot flash helper (Windows 10) - SAFE version
REM  Run inside the extracted bundle folder.
REM    flash_w202ds.bat --dry-run   preview mapping + checks only
REM    flash_w202ds.bat             interactive, type YES to flash
REM    flash_w202ds.bat -y          no prompt (batch/CI)
REM  Env overrides: IMAGES / BOOT_LABEL / ROOTFS_LABEL / EXTRA
REM    EXTRA="label:file label:file"   extra image mappings
REM ============================================================
if "%IMAGES%"=="" set "IMAGES=images"
if "%BOOT_LABEL%"=="" set "BOOT_LABEL=boot_b"
if "%ROOTFS_LABEL%"=="" set "ROOTFS_LABEL=userdata"
set "DRY=0"
set "ASSUME=0"

:parse
if "%~1"=="" goto afterparse
if /I "%~1"=="--dry-run" ( set "DRY=1" & shift & goto parse )
if /I "%~1"=="-y"        ( set "ASSUME=1" & shift & goto parse )
if /I "%~1"=="--yes"     ( set "ASSUME=1" & shift & goto parse )
if /I "%~1"=="-h"        goto help
if /I "%~1"=="--help"    goto help
echo Unknown arg: %~1
goto fail_exit
:afterparse

echo == W202DS flash plan ==
call :map "%BOOT_LABEL%"   "%IMAGES%\uboot-b-uefi.img"
call :map "%ROOTFS_LABEL%" "%IMAGES%\rootfs.ext4"
for %%P in (%EXTRA%) do (
  for /f "tokens=1,2 delims=:" %%A in ("%%P") do call :map "%%A" "%IMAGES%\%%B"
)

echo -- required image check
if not exist "%IMAGES%\uboot-b-uefi.img" ( echo ERROR: missing %IMAGES%\uboot-b-uefi.img & goto fail_exit )
if not exist "%IMAGES%\rootfs.ext4"      ( echo ERROR: missing %IMAGES%\rootfs.ext4 & goto fail_exit )

echo -- integrity check (SHA256SUMS.txt)
if exist SHA256SUMS.txt (
  powershell -NoProfile -ExecutionPolicy Bypass -Command "$ok=$true; Get-Content -LiteralPath 'SHA256SUMS.txt' | ForEach-Object { $l=$_.Trim(); if($l -eq ''){ return }; $i=$l.IndexOf('  '); if($i -lt 1){ return }; $h=$l.Substring(0,$i).Trim().ToLower(); $f=$l.Substring($i).Trim(); if($f.StartsWith('*')){ $f=$f.Substring(1) }; if(-not (Test-Path -LiteralPath $f)){ Write-Host ('MISSING '+$f); $ok=$false } else { $a=(Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower(); if($a -ne $h){ Write-Host ('BAD '+$f); $ok=$false } } }; if(-not $ok){ exit 1 }"
  if errorlevel 1 ( echo ERROR: checksum failed & goto fail_exit )
) else ( echo WARN: no SHA256SUMS.txt ^(skipped^) )

if "%DRY%"=="1" ( echo -- dry-run: nothing flashed. & goto done_ok )

where fastboot >nul 2>&1
if errorlevel 1 ( echo ERROR: fastboot.exe not found in PATH ^(put platform-tools in PATH or this folder^) & goto fail_exit )
fastboot devices | findstr /R /C:"fastboot" >nul
if errorlevel 1 ( echo ERROR: no fastboot device ^(unlock bootloader? run: fastboot devices^) & goto fail_exit )

if not "%ASSUME%"=="1" (
  set /p "ans=Proceed to FLASH boot=[%BOOT_LABEL%] rootfs=[%ROOTFS_LABEL%]?  Type YES: "
  if /I not "!ans!"=="YES" ( echo Aborted. & goto fail_exit )
)

set "FAIL=0"
call :flash "%BOOT_LABEL%"   "%IMAGES%\uboot-b-uefi.img"
if "%FAIL%"=="1" goto rollback
call :flash "%ROOTFS_LABEL%" "%IMAGES%\rootfs.ext4"
if "%FAIL%"=="1" goto rollback
for %%P in (%EXTRA%) do (
  for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
    if "!FAIL!"=="0" call :flash "%%A" "%IMAGES%\%%B"
  )
)
if "%FAIL%"=="1" goto rollback
goto done_ok

:map
set "L=%~1"
set "F=%~2"
if exist "%F%" ( for %%S in ("%F%") do echo   %F%  -^>  partition [%L%]   %%~zS bytes ) else ( echo   MISSING: %F%  -^>  [%L%] )
exit /b 0

:flash
set "L=%~1"
set "F=%~2"
echo -- flashing %F%  -^>  [%L%]
fastboot flash "%L%" "%F%"
if errorlevel 1 set "FAIL=1"
exit /b 0

:done_ok
echo.
echo -- ALL FLASHES OK.  Reboot: fastboot reboot
echo    A/B device: do NOT flash boot_a (keep slot A as fallback). First test flash boot_b + rootfs only.
if not "%ASSUME%"=="1" pause
exit /b 0

:rollback
echo.
echo !! FLASH FAILED -- rollback guidance:
echo    1) Do not reboot repeatedly into the possibly-bad target slot.
echo    2) A/B device: boot from slot A as fallback (do NOT flash boot_a).
echo    3) Re-flash stock boot/rootfs from official firmware, OR
echo    4) Recover via EDL (Unisoc BootROM) using spd_dump/ResearchDownload.
if not "%ASSUME%"=="1" pause
exit /b 1

:fail_exit
if not "%ASSUME%"=="1" pause
exit /b 1

:help
echo Usage: flash_w202ds.bat [--dry-run] [-y]
echo   IMAGES=%IMAGES%  BOOT_LABEL=%BOOT_LABEL%  ROOTFS_LABEL=%ROOTFS_LABEL%
echo   EXTRA="label:file label:file"  (extra image mappings)
exit /b 0
