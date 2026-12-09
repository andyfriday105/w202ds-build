#!/usr/bin/env python3
"""Fetch the PUBLIC W202DS firmware stock-partitions from w202ds-linux (branch 6.18.35)
and verify them against the sibling manifest.json (sha256 + size).

NOT fetched (private, supply yourself from your own device):
  - modem NV: nr_fixnv1_a / nr_fixnv2_a / nr_runtimenv1 / nr_runtimenv2 (.img, full partition)
  - modem firmware: nr_deltanv_a.img
  - audio: aw883xx_acf.bin, dsp_vbc.xml (from factory vendor/odm), param_id 0x404b0000
See private_deps/README.md and tools/redump_modem_nv.sh.
"""
import argparse, hashlib, json, os, sys, urllib.request

BASE = "https://raw.githubusercontent.com/Yeamika/w202ds-linux/6.18.35/"
MANIFESTS = [
    "Devices/modem/firmware/manifest.json",
    "Devices/sensorhub/firmware/manifest.json",
    "Devices/audio/firmware/manifest.json",
]
FILES = [
    ("Devices/modem/firmware/stock-partitions/nr_modem_a.img", "modem/firmware/nr_modem_a.img"),
    ("Devices/modem/firmware/stock-partitions/nr_phy_a.img",   "modem/firmware/nr_phy_a.img"),
    ("Devices/modem/firmware/stock-partitions/pm_sys_a.img",   "modem/firmware/pm_sys_a.img"),
    ("Devices/sensorhub/firmware/stock-partitions/ch_sys_a.img","modem/firmware/ch_sys_a.img"),
    ("Devices/audio/firmware/stock-partitions/l_agdsp_a.img",  "audio/l_agdsp_a.img"),
]

def get(url):
    with urllib.request.urlopen(url, timeout=300) as r:
        return r.read()

def manifest_index():
    idx = {}
    def walk(o, mf):
        if isinstance(o, list):
            for v in o: walk(v, mf)
        elif isinstance(o, dict):
            if o.get("sha256") and o.get("bytes") and o.get("path"):
                idx[os.path.basename(o["path"])] = (o["sha256"], int(o["bytes"]), mf)
            for v in o.values(): walk(v, mf)
    for mf in MANIFESTS:
        try: walk(json.loads(get(BASE + mf)), mf)
        except Exception as e: print("WARN: manifest %s: %s" % (mf, e))
    return idx

def write_sums(root):
    rows = []
    for dirpath, _, names in os.walk(root):
        for n in names:
            if n.endswith(".img") or n in ("aw883xx_acf.bin", "dsp_vbc.xml"):
                p = os.path.join(dirpath, n)
                rel = os.path.relpath(p, root).replace(os.sep, "/")
                rows.append((hashlib.sha256(open(p, "rb").read()).hexdigest(), os.path.getsize(p), rel))
    out = os.path.join(root, "SHA256SUMS.txt")
    with open(out, "w") as s:
        for sha, size, rel in sorted(rows, key=lambda x: x[2]):
            s.write("%s  %d  %s\n" % (sha, size, rel))
    print("wrote %s (%d files)" % (out, len(rows)))

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dir", default="private_deps", help="target private_deps dir (default: private_deps)")
    ap.add_argument("--write-sums", action="store_true", help="regenerate SHA256SUMS.txt for files present")
    a = ap.parse_args()
    os.makedirs(os.path.join(a.dir, "modem/firmware"), exist_ok=True)
    os.makedirs(os.path.join(a.dir, "audio"), exist_ok=True)
    idx = manifest_index(); bad = 0
    for remote, dest in FILES:
        name = os.path.basename(remote); dst = os.path.join(a.dir, dest)
        print("Fetching", remote)
        try: data = get(BASE + remote)
        except Exception as e: print("  ERROR fetch:", e); bad += 1; continue
        exp = idx.get(name)
        if not exp:
            print("  WARN: no manifest entry, writing unverified"); open(dst, "wb").write(data); continue
        sha, size, mf = exp
        if len(data) != size: print("  SIZE MISMATCH: %d != %d (%s)" % (len(data), size, mf)); bad += 1; continue
        if hashlib.sha256(data).hexdigest() != sha: print("  SHA256 MISMATCH"); bad += 1; continue
        print("  verified %d bytes, sha=%s... (%s)" % (size, sha[:12], mf))
        open(dst, "wb").write(data)
    if a.write_sums: write_sums(a.dir)
    print("\nPublic firmware: %s" % ("OK" if bad == 0 else "%d problem(s)" % bad))
    print("STILL NEEDED (private, from your device): modem/nv/*.img (fixnv1/2, runtimenv1/2), "
          "modem/firmware/nr_deltanv_a.img, audio/{aw883xx_acf.bin, dsp_vbc.xml}. Then re-run --write-sums.")
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
