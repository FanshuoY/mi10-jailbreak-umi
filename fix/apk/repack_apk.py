#!/usr/bin/env python3
# repack_apk.py <src.apk> <dist_dir> <out_unsigned.apk>
# Replace assets/* with dist files, drop old META-INF signatures (apksigner re-signs).
import sys, zipfile, os

src, dist, out = sys.argv[1], sys.argv[2], sys.argv[3]
ASSETS = ["gl12-ndk", "setuproot", "kernelsu-umi.ko", "ksu-setup.sh", "mi10_jailbreak.sh"]

zin = zipfile.ZipFile(src)
seen = set()
with zipfile.ZipFile(out, "w") as zout:
    for info in zin.infolist():
        name = info.filename
        if name.startswith("META-INF/"):
            print("drop old signature:", name)
            continue
        zi = zipfile.ZipInfo(name, date_time=info.date_time)
        zi.compress_type = info.compress_type
        zi.external_attr = info.external_attr
        if name.startswith("assets/") and name[len("assets/"):] in ASSETS:
            fname = name[len("assets/"):]
            data = open(os.path.join(dist, fname), "rb").read()
            zout.writestr(zi, data)
            seen.add(fname)
            print("replace %-24s %d bytes (compress=%d)" % (name, len(data), info.compress_type))
        else:
            zout.writestr(zi, zin.read(name))
            print("keep    %-24s %d bytes" % (name, info.file_size))

missing = [a for a in ASSETS if a not in seen]
if missing:
    print("missing assets in src apk:", missing)
    sys.exit(1)
print("wrote", out, os.path.getsize(out), "bytes")
