@echo off
REM Re-dump W202DS modem NV *full partitions* via spd_dump.exe (run on your PC, NOT in CI).
REM Requires spd_dump.exe + fdl1-dl.bin / fdl2-dl.bin in current dir.
setlocal
set OUT=%~1
if "%OUT%"=="" set OUT=private_deps\modem\nv
if not exist "%OUT%" mkdir "%OUT%"
spd_dump exec_addr 0x65012f48 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0xb4fffe00 exec ^
  read_part nr_fixnv1_a 0 0x3200000 %OUT%\nr_fixnv1_a.img ^
  read_part nr_fixnv2_a 0 0x3200000 %OUT%\nr_fixnv2_a.img ^
  read_part nr_runtimenv1 0 0x3700000 %OUT%\nr_runtimenv1.img ^
  read_part nr_runtimenv2 0 0x3700000 %OUT%\nr_runtimenv2.img ^
  reset
echo Done: %OUT%
