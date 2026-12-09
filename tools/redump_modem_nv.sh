#!/usr/bin/env bash
# Re-dump W202DS modem NV *full partitions* via spd_dump (run on your PC, NOT in CI).
# Requires: spd_dump + fdl1-dl.bin / fdl2-dl.bin in current dir.
set -euo pipefail
OUT="${1:-private_deps/modem/nv}"
mkdir -p "$OUT"
echo "Output -> $OUT"
# Required full-partition sizes (W202DS modem runtime):
#   nr_fixnv1_a / nr_fixnv2_a  = 0x3200000 = 52428800
#   nr_runtimenv1 / nr_runtimenv2 = 0x3700000 = 57671680
spd_dump exec_addr 0x65012f48 \
  fdl fdl1-dl.bin 0x65000800 \
  fdl fdl2-dl.bin 0xb4fffe00 exec -- \
  read_part nr_fixnv1_a 0 0x3200000 "$OUT/nr_fixnv1_a.img" \
  read_part nr_fixnv2_a 0 0x3200000 "$OUT/nr_fixnv2_a.img" \
  read_part nr_runtimenv1 0 0x3700000 "$OUT/nr_runtimenv1.img" \
  read_part nr_runtimenv2 0 0x3700000 "$OUT/nr_runtimenv2.img" \
  reset
check(){ local s; s=$(stat -c%s "$1" 2>/dev/null || stat -f%z "$1"); if [ "$s" = "$2" ]; then echo "OK  $1 ($s)"; else echo "BAD $1=$s expected $2" >&2; exit 1; fi; }
check "$OUT/nr_fixnv1_a.img"   52428800
check "$OUT/nr_fixnv2_a.img"   52428800
check "$OUT/nr_runtimenv1.img" 57671680
check "$OUT/nr_runtimenv2.img" 57671680
echo "Done. Now recompute private_deps/SHA256SUMS.txt (sha256 + size + relative path) and commit."
