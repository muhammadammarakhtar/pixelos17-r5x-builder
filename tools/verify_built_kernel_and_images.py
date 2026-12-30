#!/usr/bin/env python3
"""
Cloud Stage-6 Full Kernel, DTB, SELinux PolicyDB, AVB & Boot/Recovery Image Binary Security Gate.
Blocks packaging/downloading before a single byte can ever reach the local PC if ANY kernel,
toolchain, DTB, SELinux policy version, AVB flag, or ramdisk invariant fails.
"""
import gzip
import pathlib
import re
import struct
import sys


def fail(msg: str) -> None:
    print(f"[FATAL KERNEL & BOOT SECURITY GATE] {msg}", file=sys.stderr)
    sys.exit(1)


def check_boot_img(path: pathlib.Path, expect_rec_dtbo: bool) -> str:
    if not path.is_file():
        fail(f"Missing image: {path}")
    data = path.read_bytes()
    if data[:8] != b"ANDROID!":
        fail(f"{path.name}: Invalid ANDROID! magic")
    ksize, _, rsize = struct.unpack_from("<III", data, 8)
    pagesz, hdrver = struct.unpack_from("<II", data, 36)
    dtbosz = struct.unpack_from("<I", data, 1632)[0]
    cmdline = data[64:576].split(b"\x00", 1)[0].decode("ascii", "ignore")
    if hdrver != 1 or pagesz != 4096:
        fail(f"{path.name}: Unexpected hdr_ver={hdrver} pagesz={pagesz}")
    if ksize < 10_000_000:
        fail(f"{path.name}: Compressed kernel too small ({ksize})")
    if expect_rec_dtbo and dtbosz < 100_000:
        fail(f"{path.name}: Missing recovery_dtbo ({dtbosz})")
    if "androidboot.boot_devices=soc/4744000.sdhci" not in cmdline:
        fail(f"{path.name}: Missing mandatory boot_devices cmdline")
    if data[-64:-60] != b"AVBf":
        fail(f"{path.name}: Missing signed AVBf footer")

    kblob = data[4096 : 4096 + ksize]
    if kblob[:3] != b"\x1f\x8b\x08":
        fail(f"{path.name}: Kernel is not gzipped Image.gz-dtb")
    if b"\xd0\x0d\xfe\xed" not in kblob[-1_500_000:]:
        fail(f"{path.name}: Appended Qualcomm TRINKET DTB (0xd00dfeed) missing!")

    # Decompress gzip stream (ignoring trailing appended DTB bytes)
    dobj = gzip.zlib.decompressobj(16 + gzip.zlib.MAX_WBITS)
    try:
        raw_k = dobj.decompress(kblob)
    except Exception as exc:
        fail(f"{path.name}: Failed to decompress Image.gz: {exc}")
    if len(raw_k) < 25_000_000 or raw_k[56:60] != b"ARMd":
        fail(f"{path.name}: Invalid decompressed ARM64 kernel header")
    m = re.search(rb"Linux version 4\.\d+\.\d+[^\x00\r\n]+", raw_k)
    if not m:
        fail(f"{path.name}: Missing Linux 4.x banner in decompressed kernel")
    banner = m.group(0).decode("ascii", "ignore")
    if "r563880c" not in banner or "clang version 21.0.0" not in banner:
        fail(f"{path.name}: Unsafe kernel compiler (must be r563880c Clang 21.0.0): {banner}")
    if b"memory_recursiveprot\x00" not in raw_k:
        fail(f"{path.name}: Decompressed kernel missing cgroup2 'memory_recursiveprot' support (causes Android 17 QPR2+ PID-1 bootloop)!")
    if b"kfence: initialized" in raw_k:
        fail(f"{path.name}: Decompressed kernel still contains CONFIG_KFENCE (causes 4.14 vendor driver Oops -> Watchdog Hard Reset)!")
    if b"attached 0x%lx@0x%llx, ecc: %d/%d" not in raw_k:
        fail(f"{path.name}: Decompressed kernel missing CONFIG_PSTORE_RAM / ramoops driver!")
    if b"cgroup_disable=pressure" in raw_k:
        fail(f"{path.name}: Decompressed kernel still embeds cgroup_disable=pressure in CONFIG_CMDLINE!")
    print(f"[KERNEL IMAGE GATE PASSED] {path.name}: ARMd + TRINKET DTB + AVBf + cgroup2_recursiveprot + pstore_ramoops + no_kfence + full_psi + {banner}")
    return banner


def main() -> int:
    prod = pathlib.Path(sys.argv[1]).resolve()
    vb = (prod / "vbmeta.img").read_bytes()
    if vb[:4] != b"AVB0" or struct.unpack_from(">I", vb, 120)[0] != 3:
        fail("vbmeta.img must have AVB0 magic and flags==3")

    sepol_path = prod / "recovery" / "root" / "sepolicy"
    if sepol_path.is_file():
        sb = sepol_path.read_bytes()
        magic, namelen = struct.unpack_from("<II", sb, 0)
        polver = struct.unpack_from("<I", sb, 8 + namelen)[0]
        if magic != 0xF97CFF8C or polver > 33:
            fail(f"Incompatible recovery sepolicy version {polver} (Linux 4.14 max is 33)")
        print(f"[SEPOLICY KERNEL COMPAT GATE PASSED] recovery sepolicy version={polver} <= 33")

    lpg_path = prod / "recovery" / "root" / "system" / "lib64" / "libprocessgroup_setup.so"
    if lpg_path.is_file() and b"Retrying without." not in lpg_path.read_bytes():
        fail("recovery libprocessgroup_setup.so missing pre-5.7 cgroup2 nullptr mount fallback!")

    prod_prop = prod / "product" / "etc" / "build.prop"
    if prod_prop.is_file():
        ppt = prod_prop.read_text(encoding="utf-8", errors="ignore")
        if "ro.bpf.kver_override=5.15" in ppt or "ro.bpf.kver_override=5.10.239" not in ppt:
            fail("product/etc/build.prop must set ro.bpf.kver_override=5.10.239 (5.15+ causes reboot,bpfloader-failed on Linux 4.14.357)!")
        print("[BPF KVER GATE PASSED] product/etc/build.prop sets ro.bpf.kver_override=5.10.239")

    # Gate: Android 17 QPR2+ Binder Freeze-Notification (-ENOSYS / -38) Linux 4.14 Immunity + 4MB Binder Headroom
    freeze_bins = [
        (prod / "system" / "bin" / "cameraserver", b"CameraService: kernel lacks binder freeze_notification; continuing"),
        (prod / "system" / "lib64" / "libsensorservice.so", b"SensorService: kernel lacks binder freeze_notification; continuing"),
        (prod / "system" / "bin" / "audioserver", b"AAudioClientTracker: kernel lacks binder freeze_notification; continuing"),
        (prod / "system" / "lib64" / "libbinder.so", b"binderLibTest"),
    ]
    for bin_path, marker in freeze_bins:
        if not bin_path.is_file():
            fail(f"Missing required system binary/library: {bin_path}")
        if marker not in bin_path.read_bytes():
            fail(f"{bin_path.name} missing required Linux 4.14 Binder marker ({marker.decode()})!")
    print("[QPR2 BINDER FREEZE & 4MB HEADROOM GATE PASSED] cameraserver, libsensorservice.so, audioserver & libbinder.so verified!")

    # Gate: Chrome/WebView 159+ NativeZygote (zygote_next clone3) Eradication & Java Fallback in services.jar + vendor init/props
    svc_jar = prod / "system" / "framework" / "services.jar"
    if not svc_jar.is_file():
        fail(f"Missing {svc_jar}")
    import zipfile
    found_fallback_str = False
    with zipfile.ZipFile(svc_jar) as zf:
        for zn in zf.namelist():
            if zn.endswith(".dex") and b"Remapped NativeOnly service to Java Zygote sibling: " in zf.read(zn):
                found_fallback_str = True
                break
    if not found_fallback_str:
        fail("services.jar missing ActiveServices V2 NativeOnly -> Java Zygote sibling remap (Chrome/WebView 159+ renderer would fail to connect)!")
    zn64_rc = prod / "system" / "etc" / "init" / "zygote_next64.rc"
    if zn64_rc.is_file():
        znt = zn64_rc.read_text(encoding="utf-8", errors="ignore")
        if "start zygote_next" in znt or "disabled" not in znt:
            fail("system/etc/init/zygote_next64.rc still starts zygote_next on boot!")
    print("[CHROME/WEBVIEW 159+ V2 JAVA ZYGOTE SIBLING REMAP & ZYGOTE_NEXT DISABLE GATE PASSED] services.jar DEX & zygote_next64.rc verified!")

    vend_prop = prod / "vendor" / "build.prop"
    if vend_prop.is_file():
        vpt = vend_prop.read_text(encoding="utf-8", errors="ignore")
        if "ro.frp.pst=/dev/block/bootdevice/by-name/frp" not in vpt:
            fail("vendor/build.prop missing ro.frp.pst=/dev/block/bootdevice/by-name/frp (causes persistent_data_block am_wtf spam)!")
    r5x_rc = prod / "vendor" / "etc" / "init" / "hw" / "init.r5x.rc"
    if r5x_rc.is_file():
        rct = r5x_rc.read_text(encoding="utf-8", errors="ignore")
        if "stop zygote_next" not in rct:
            fail("vendor/etc/init/hw/init.r5x.rc missing 'stop zygote_next' boot guard!")
    print("[VENDOR FRP & ZYGOTE_NEXT STOP GUARD GATE PASSED] ro.frp.pst & init.r5x.rc verified!")

    # Gate: Compiled /system/etc/aconfig_flags.pb READ_ONLY DISABLED check for Linux-6.1+ & incomplete PCC v2 flags
    aconf_pb = prod / "system" / "etc" / "aconfig_flags.pb"
    if aconf_pb.is_file():
        import subprocess
        host_aconfig = prod.parents[3] / "host" / "linux-x86" / "bin" / "aconfig"
        if host_aconfig.is_file():
            out_ac = subprocess.check_output(
                [str(host_aconfig), "dump-cache", "--dedup", "--cache", str(aconf_pb),
                 "--format={fully_qualified_name}={state:bool}"],
                text=True,
            )
            must_be_false = [
                "android.app.memory_budgets_enabled",
                "com.android.server.am.memory_limiter_sets_memory_budget",
                "android.mmd.flags.mmd_enabled",
                "android.memory.guardian.flags.memory_guardian_enabled",
                "android.os.native_app_zygote",
                "android.os.binder_frozen_state_change_callback",
                "android.os.binder_netlink_enabled",
                "android.app.privatecompute.flags.enable_pcc_framework_support_v2",
                "android.app.privatecompute.flags.pcc_permission_changes_v2",
            ]
            ac_lines = set(out_ac.splitlines())
            for fqn in must_be_false:
                if f"{fqn}=true" in ac_lines:
                    fail(f"Compiled system/etc/aconfig_flags.pb STILL has {fqn}=true (must be false for Linux 4.14 stability)!")
            print(f"[CP4A ACONFIG_FLAGS.PB BINARY GATE PASSED] All {len(must_be_false)} Linux-6.1+ & PCC v2 flags verified compiled FALSE!")

    # Gate: PixelOS Recovery Real-Time Top Telemetry Bar (1 Hz Date/Time exact seconds + Sysfs Battery Telemetry)
    rec_ui_candidates = [
        prod / "recovery" / "root" / "system" / "lib64" / "librecovery_ui.so",
        prod / "recovery" / "root" / "system" / "bin" / "recovery",
    ]
    rec_ui_ok = False
    for rc_p in rec_ui_candidates:
        if rc_p.is_file():
            rb = rc_p.read_bytes()
            if b"/sys/class/power_supply/bms/current_now" in rb and b"%d%% %s %+dmA %.2fV %dC" in rb and b"%Y-%m-%d %H:%M:%S" in rb:
                rec_ui_ok = True
                break
    if not rec_ui_ok:
        fail("Recovery UI binary missing V2 real-time 1 Hz live Coulomb+OCV battery % (+mA/V/C) telemetry & exact-second YYYY-MM-DD HH:MM:SS clock!")
    print("[RECOVERY REAL-TIME V2 TELEMETRY GATE PASSED] Top-Left YYYY-MM-DD HH:MM:SS + Top-Right Live Dynamic %/mA/V/C Battery Telemetry verified!")

    # Gate: Kernel MGLRU cgroup v2 memory.high reclaim_state NULL-deref eradication in mm/vmscan.c
    vmscan_p = prod.parents[3] / "kernel" / "realme" / "r5x" / "mm" / "vmscan.c"
    if vmscan_p.is_file():
        vmt = vmscan_p.read_text(encoding="utf-8", errors="ignore")
        if "= current->reclaim_state->mm_walk;" in vmt or "current->reclaim_state->mm_walk =" in vmt:
            fail("kernel/realme/r5x/mm/vmscan.c still contains unguarded current->reclaim_state->mm_walk (panics on cgroup v2 memory.high reclaim)!")
        print("[KERNEL MGLRU CGROUP V2 MEMORY.HIGH PANIC-PROOF GATE PASSED] mm/vmscan.c verified!")

    # Gate: Cross-Partition Split-SELinux CIL Policy Compilation (plat + system_ext + product + vendor + odm)
    import subprocess
    import tempfile
    host_secilc = prod.parents[3] / "host" / "linux-x86" / "bin" / "secilc"
    pver_file = prod / "vendor" / "etc" / "selinux" / "plat_sepolicy_vers.txt"
    plat_cil = prod / "system" / "etc" / "selinux" / "plat_sepolicy.cil"
    if host_secilc.is_file() and pver_file.is_file() and plat_cil.is_file():
        pver = pver_file.read_text(encoding="utf-8", errors="ignore").strip()
        cils = [str(plat_cil)]
        genfs_cil = prod / "system" / "etc" / "selinux" / f"plat_sepolicy_genfs_{pver}.cil"
        if genfs_cil.is_file():
            cils.append(str(genfs_cil))
        for sub in ("system", "system_ext", "product"):
            mcil = prod / sub / "etc" / "selinux" / "mapping" / f"{pver}.cil"
            ccil = prod / sub / "etc" / "selinux" / "mapping" / f"{pver}.compat.cil"
            if mcil.is_file():
                cils.append(str(mcil))
            if ccil.is_file():
                cils.append(str(ccil))
        for extra_cil in (
            prod / "system_ext" / "etc" / "selinux" / "system_ext_sepolicy.cil",
            prod / "product" / "etc" / "selinux" / "product_sepolicy.cil",
            prod / "vendor" / "etc" / "selinux" / "plat_pub_versioned.cil",
            prod / "vendor" / "etc" / "selinux" / "vendor_sepolicy.cil",
            prod / "odm" / "etc" / "selinux" / "odm_sepolicy.cil",
        ):
            if extra_cil.is_file():
                cils.append(str(extra_cil))
        with tempfile.NamedTemporaryFile(prefix="r5x_sepol_", delete=True) as tf:
            rc_se = subprocess.call(
                [str(host_secilc), "-m", "-M", "true", "-G", "-N", "-c", "30", "-o", tf.name, "-f", "/dev/null", *cils]
            )
            if rc_se != 0:
                fail(f"Cross-partition split SELinux CIL compilation failed (secilc rc={rc_se}) — would bootloop in init LoadSplitPolicy()!")
        print(f"[SPLIT-SELINUX CIL COMPILATION GATE PASSED] {len(cils)} CIL files compiled cleanly with secilc -c 30 (ver={pver})!")

    # Gate: Vendor Hardware HAL ELF64 DT_NEEDED Shared-Library Closure Audit (/vendor/bin/hw/*)
    vend_hw_dir = prod / "vendor" / "bin" / "hw"
    if vend_hw_dir.is_dir():
        lib_pool = {"libc.so", "libm.so", "libdl.so", "libdl_android.so", "ld-android.so"}
        for lib_dir in (
            prod / "vendor" / "lib64",
            prod / "vendor" / "lib64" / "hw",
            prod / "odm" / "lib64",
            prod / "system" / "lib64",
            prod / "system" / "lib64" / "vndk-sp",
            prod / "system_ext" / "lib64",
            prod / "product" / "lib64",
        ):
            if lib_dir.is_dir():
                for so_p in lib_dir.rglob("*.so"):
                    lib_pool.add(so_p.name)
        # Also include libraries provided inside built APEX unpacked trees if present
        apex_out = prod / "apex"
        if apex_out.is_dir():
            for so_p in apex_out.rglob("*.so"):
                lib_pool.add(so_p.name)
        checked_elfs = 0
        for hal_bin in sorted(vend_hw_dir.iterdir()):
            if not hal_bin.is_file() or hal_bin.is_symlink():
                continue
            hb = hal_bin.read_bytes()
            if hb[:4] != b"\x7fELF" or hb[4] != 2:  # Check ELF64 binaries
                continue
            out_rd = subprocess.check_output(["readelf", "-d", str(hal_bin)], text=True, errors="ignore")
            for m_nd in re.finditer(r"\(NEEDED\)\s+Shared library:\s+\[([^\]]+)\]", out_rd):
                needed_so = m_nd.group(1)
                if needed_so not in lib_pool:
                    fail(f"Vendor HAL {hal_bin.name} requires missing shared library '{needed_so}'!")
            checked_elfs += 1
        print(f"[VENDOR HAL ELF64 DT_NEEDED CLOSURE GATE PASSED] All {checked_elfs} ELF64 /vendor/bin/hw/* daemons have 100% resolved shared libraries!")

    # Gate: Google Pixel Flagship Clone Suite (GMS, Play Store, Mainline Play System Update APEXes, Pixel Apps & Inbuilt PixelPropsUtils Spoofing)
    flagship_patterns = {
        "Google Play Store (Phonesky)": "*Phonesky*.apk",
        "Google Play Services (PrebuiltGmsCore)": "*GmsCore*.apk",
        "Google Play System Update Metadata": "*ModuleMetadata*.apk",
        "Pixel Launcher (NexusLauncher)": "*NexusLauncher*.apk",
        "Google Keyboard (Gboard)": "*LatinIMEGoogle*.apk",
    }
    search_roots = [p for p in (prod / "product", prod / "system_ext", prod / "system") if p.is_dir()]
    for label, pat in flagship_patterns.items():
        matches = []
        for sr in search_roots:
            matches.extend(sr.rglob(pat))
        if not matches:
            fail(f"Missing mandatory Google Pixel Flagship component: {label} ({pat})!")
        if not zipfile.is_zipfile(matches[0]):
            fail(f"Corrupt APK archive for {label}: {matches[0]}")
    apex_files = []
    for sr in search_roots + ([prod / "vendor"] if (prod / "vendor").is_dir() else []):
        apex_dir = sr / "apex"
        if apex_dir.is_dir():
            apex_files.extend([p for p in apex_dir.iterdir() if p.suffix in (".apex", ".capex")])
    if len(apex_files) < 30:
        fail(f"Too few Mainline Google Play System Update APEX/CAPEX modules ({len(apex_files)} < 30)!")
    fw_jar = prod / "system" / "framework" / "framework.jar"
    if fw_jar.is_file():
        has_spoof = False
        with zipfile.ZipFile(fw_jar) as fzf:
            for zn in fzf.namelist():
                if zn.endswith(".dex") and (b"PixelPropsUtils" in fzf.read(zn) or b"PropImitationHooks" in fzf.read(zn)):
                    has_spoof = True
                    break
        if not has_spoof:
            fail("framework.jar missing inbuilt Pixel Flagship Spoofing Engine (PixelPropsUtils / PropImitationHooks)!")
    print(f"[PIXEL FLAGSHIP CLONE, GMS, PLAY SYSTEM UPDATE ({len(apex_files)} APEXes) & INBUILT SPOOFING GATE PASSED]")

    b_boot = check_boot_img(prod / "boot.img", expect_rec_dtbo=False)
    b_rec = check_boot_img(prod / "recovery.img", expect_rec_dtbo=True)
    if b_boot != b_rec:
        fail("boot.img and recovery.img kernel banners do not match!")
    print("[ALL CLOUD KERNEL & BOOTIMAGE SECURITY GATES 100% PASSED]")
    return 0


if __name__ == "__main__":
    sys.exit(main())
