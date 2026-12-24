#!/usr/bin/env python3
"""
Autonomous Stage-4 Self-Healing Scanner for vendor/realme/r5x/Android.bp.
Whenever a future Android OS / QPR / QSSI merge removes legacy HIDL/AIDL
vendor_available interface definitions from vendor/qcom/opensource/* or hardware/*,
any soc_specific/proprietary module in vendor/realme/r5x/Android.bp that links
against the bare name (<iface>) while a <iface>_vendor twin exists in Android.bp
is automatically healed to link against <iface>_vendor before soong_build runs.
"""
import os
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else pathlib.Path.cwd()
R5X_VENDOR = ROOT / "vendor/realme/r5x"
BP_PATH = R5X_VENDOR / "Android.bp"

if not BP_PATH.is_file():
    sys.exit(0)

tree_ifaces = set()
for top in ["vendor", "hardware", "device", "system", "frameworks", "packages"]:
    base = ROOT / top
    if not base.exists():
        continue
    for dirpath, dirnames, filenames in os.walk(base):
        dirnames[:] = [d for d in dirnames if d not in (".git", "proprietary")]
        if dirpath.startswith(str(R5X_VENDOR)):
            dirnames[:] = []
            continue
        if "Android.bp" in filenames:
            p = pathlib.Path(dirpath) / "Android.bp"
            try:
                txt = p.read_text(errors="ignore")
                for m in re.finditer(r'name:\s*"([^"]+)"', txt):
                    tree_ifaces.add(m.group(1))
            except Exception:
                pass

bp_text = BP_PATH.read_text()
lines = bp_text.splitlines(keepends=True)
blocks = []
cur = []
depth = 0
for line in lines:
    if depth > 0 or ("{" in line and not line.lstrip().startswith("//")):
        cur.append(line)
        depth += line.count("{") - line.count("}")
        if depth == 0:
            blocks.append("".join(cur))
            cur = []
    else:
        blocks.append(line)

vendor_twins = set()
non_vendor_only = set()
for blk in blocks:
    if not blk.lstrip() or "{" not in blk:
        continue
    m = re.search(r'name:\s*"([^"]+)"', blk)
    if not m:
        continue
    name = m.group(1)
    is_vendor = ("soc_specific: true" in blk) or ("device_specific: true" in blk) or ("proprietary: true" in blk)
    is_vendor_avail = "vendor_available: true" in blk
    if is_vendor and name.endswith("_vendor"):
        vendor_twins.add(name[:-7])
    elif not is_vendor and not is_vendor_avail:
        non_vendor_only.add(name)

need_vendor_suffix = (vendor_twins & non_vendor_only) - tree_ifaces
if not need_vendor_suffix:
    print("[AUTO-HEAL VENDOR BP] 0 missing upstream vendor_available interfaces; Android.bp is 100% clean.")
    sys.exit(0)

patched_count = 0
new_blocks = []
for blk in blocks:
    if "{" in blk and (("soc_specific: true" in blk) or ("device_specific: true" in blk) or ("proprietary: true" in blk)):
        def repl_shared(match):
            global patched_count
            body = match.group(1)
            for target in sorted(need_vendor_suffix):
                pat = f'"{re.escape(target)}"'
                if re.search(pat, body):
                    body_new = re.sub(pat, f'"{target}_vendor"', body)
                    if body_new != body:
                        patched_count += 1
                        body = body_new
            return f"shared_libs: [{body}]"
        blk = re.sub(r"shared_libs:\s*\[([^\]]*)\]", repl_shared, blk, flags=re.S)
    new_blocks.append(blk)

if patched_count > 0:
    BP_PATH.write_text("".join(new_blocks))
    print(f"[AUTO-HEAL VENDOR BP] Automatically healed {patched_count} vendor shared_libs references across {len(need_vendor_suffix)} upstream-removed interfaces!")
else:
    print("[AUTO-HEAL VENDOR BP] All vendor shared_libs references already point to *_vendor.")
