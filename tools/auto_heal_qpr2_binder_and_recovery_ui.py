#!/usr/bin/env python3
"""
Stage-4 Zero-Quota Autonomous Healer & Gate for:
1. Android 17 QPR2+ (CP4A+) Binder Freeze-Notification (-ENOSYS / INVALID_OPERATION = -38)
   on Linux kernels < 6.1 (e.g. Realme 5s Linux 4.14.357):
   - CameraService::ServiceListener::initialize (prevents BiometricService SystemServer G-logo bootloop)
   - SensorService::registerClientListener / unregisterClientListener (prevents all 21 sensors failing)
   - AAudioClientTracker::registerClient (prevents AAudio/Oboe client registration failure)
2. PixelOS Recovery Real-Time Top Telemetry Bar Enhancement:
   - Top-Left: ONLY current local Date & Time down to exact seconds (YYYY-MM-DD HH:MM:SS),
     auto-calibrated from Qualcomm /dev/block/bootdevice/by-name/persist time/ats_* + rtc0/since_epoch.
   - Top-Right: Live 1 Hz Sysfs Battery Telemetry (% + CHG/FULL/BAT + Voltage + Temp + Battery Gauge)
     without ever needing to reboot into recovery.
"""
import pathlib
import re
import sys


def fail(msg: str) -> None:
    print(f"[FATAL QPR2 BINDER & RECOVERY UI GATE] {msg}", file=sys.stderr)
    sys.exit(1)


def heal_camera_service(work_dir: pathlib.Path) -> None:
    p = work_dir / "frameworks/av/services/camera/libcameraservice/CameraService.cpp"
    if not p.is_file():
        fail(f"Missing {p}")
    txt = p.read_text(encoding="utf-8")
    marker = "CameraService: kernel lacks binder freeze_notification; continuing"
    if marker in txt:
        print("[BINDER FREEZE GATE] CameraService.cpp already patched.")
        return

    target = (
        "    // 2. Register for frozen state changes\n"
        "    if (flags::camera_freeze_aware() && !isVendorListener()) {\n"
        '        ALOGV("ServiceListener add frozen state change callback");\n'
        "        mFrozenCallback = sp<CameraFrozenStateCallback>::make(this, mListenerPid);\n"
        "        ret = remoteBinder->addFrozenStateChangeCallback(mFrozenCallback);\n"
        "    }\n"
        "    return ret;"
    )
    replacement = (
        "    // 2. Register for frozen state changes\n"
        "    if (flags::camera_freeze_aware() && !isVendorListener()) {\n"
        '        ALOGV("ServiceListener add frozen state change callback");\n'
        "        mFrozenCallback = sp<CameraFrozenStateCallback>::make(this, mListenerPid);\n"
        "        ret = remoteBinder->addFrozenStateChangeCallback(mFrozenCallback);\n"
        "        if (ret == INVALID_OPERATION) {\n"
        "            static bool sLoggedNoFreeze = false;\n"
        "            if (!sLoggedNoFreeze) {\n"
        f'                ALOGI("{marker}");\n'
        "                sLoggedNoFreeze = true;\n"
        "            }\n"
        "            mFrozenCallback.clear();\n"
        "            ret = NO_ERROR;\n"
        "        }\n"
        "    }\n"
        "    return ret;"
    )
    if target not in txt:
        fail("CameraService.cpp ServiceListener::initialize pattern mismatch; manual audit needed!")
    p.write_text(txt.replace(target, replacement, 1), encoding="utf-8", newline="\n")
    print("[AUTO-HEAL BINDER FREEZE] Patched CameraService::ServiceListener::initialize for Linux 4.14!")


def heal_sensor_service(work_dir: pathlib.Path) -> None:
    p = work_dir / "frameworks/native/services/sensorservice/SensorService.cpp"
    if not p.is_file():
        fail(f"Missing {p}")
    txt = p.read_text(encoding="utf-8")
    marker = "SensorService: kernel lacks binder freeze_notification; continuing"
    if marker in txt:
        print("[BINDER FREEZE GATE] SensorService.cpp already patched.")
        return

    t1 = (
        "    status_t frozenErr = binder->addFrozenStateChangeCallback(recipient);\n"
        "    if (frozenErr != OK) {\n"
        '        ALOGE("Failed to addFrozenStateChangeCallback (pid=%d, uid=%d), error=%d. Aborting "\n'
        '              "registration.", pid, uid, frozenErr);\n'
        "        unregisterClientListener(binder);\n"
        "        return frozenErr;\n"
        "    }"
    )
    r1 = (
        "    status_t frozenErr = binder->addFrozenStateChangeCallback(recipient);\n"
        "    if (frozenErr == INVALID_OPERATION) {\n"
        "        static bool sLoggedNoFreeze = false;\n"
        "        if (!sLoggedNoFreeze) {\n"
        f'            ALOGI("{marker}");\n'
        "            sLoggedNoFreeze = true;\n"
        "        }\n"
        "    } else if (frozenErr != OK) {\n"
        '        ALOGE("Failed to addFrozenStateChangeCallback (pid=%d, uid=%d), error=%d. Aborting "\n'
        '              "registration.", pid, uid, frozenErr);\n'
        "        unregisterClientListener(binder);\n"
        "        return frozenErr;\n"
        "    }"
    )
    t2 = (
        "        status_t removeErr = binder->removeFrozenStateChangeCallback(recipient);\n"
        "        if (removeErr != OK && removeErr != DEAD_OBJECT) {"
    )
    r2 = (
        "        status_t removeErr = binder->removeFrozenStateChangeCallback(recipient);\n"
        "        if (removeErr != OK && removeErr != DEAD_OBJECT &&\n"
        "            removeErr != INVALID_OPERATION && removeErr != NAME_NOT_FOUND) {"
    )
    if t1 not in txt or t2 not in txt:
        fail("SensorService.cpp add/removeFrozenStateChangeCallback pattern mismatch!")
    txt = txt.replace(t1, r1, 1).replace(t2, r2, 1)
    p.write_text(txt, encoding="utf-8", newline="\n")
    print("[AUTO-HEAL BINDER FREEZE] Patched SensorService.cpp for Linux 4.14!")


def heal_aaudio_tracker(work_dir: pathlib.Path) -> None:
    p = work_dir / "frameworks/av/services/oboeservice/AAudioClientTracker.cpp"
    if not p.is_file():
        fail(f"Missing {p}")
    txt = p.read_text(encoding="utf-8")
    marker = "AAudioClientTracker: kernel lacks binder freeze_notification; continuing"
    if marker in txt:
        print("[BINDER FREEZE GATE] AAudioClientTracker.cpp already patched.")
        return

    t1 = (
        "        status = binder->linkToDeath(notificationClient);\n"
        '        ALOGW_IF(status != NO_ERROR, "registerClient() linkToDeath = %d\\n", status);\n'
        "        status = binder->addFrozenStateChangeCallback(notificationClient);\n"
        '        ALOGW_IF(status != NO_ERROR, "registerClient() addFrozenStateChangeCallback = %d\\n",\n'
        "                 status);\n"
        "        return AAudioConvert_androidToAAudioResult(status);"
    )
    r1 = (
        "        status = binder->linkToDeath(notificationClient);\n"
        '        ALOGW_IF(status != NO_ERROR, "registerClient() linkToDeath = %d\\n", status);\n'
        "        status_t freezeStatus = binder->addFrozenStateChangeCallback(notificationClient);\n"
        "        if (freezeStatus == INVALID_OPERATION) {\n"
        "            static bool sLoggedNoFreeze = false;\n"
        "            if (!sLoggedNoFreeze) {\n"
        f'                ALOGI("{marker}");\n'
        "                sLoggedNoFreeze = true;\n"
        "            }\n"
        "        } else if (freezeStatus != NO_ERROR) {\n"
        '            ALOGW("registerClient() addFrozenStateChangeCallback = %d\\n", freezeStatus);\n'
        "        }\n"
        "        return AAudioConvert_androidToAAudioResult(status);"
    )
    t2 = (
        "                status = binder->addFrozenStateChangeCallback(notificationClient);\n"
        "                if (status != NO_ERROR) {\n"
        '                    ALOGE("registerClient() addFrozenStateChangeCallback status = %d\\n",\n'
        "                          status);\n"
        "                }"
    )
    r2 = (
        "                status_t freezeStatus = binder->addFrozenStateChangeCallback(notificationClient);\n"
        "                if (freezeStatus != NO_ERROR && freezeStatus != INVALID_OPERATION) {\n"
        '                    ALOGE("registerClient() addFrozenStateChangeCallback status = %d\\n",\n'
        "                          freezeStatus);\n"
        "                }"
    )
    if t1 not in txt or t2 not in txt:
        fail("AAudioClientTracker.cpp registerClient pattern mismatch!")
    txt = txt.replace(t1, r1, 1).replace(t2, r2, 1)
    p.write_text(txt, encoding="utf-8", newline="\n")
    print("[AUTO-HEAL BINDER FREEZE] Patched AAudioClientTracker.cpp for Linux 4.14!")


def heal_recovery_realtime_ui(work_dir: pathlib.Path) -> None:
    hdr_p = work_dir / "bootable/recovery/recovery_ui/include/recovery_ui/screen_ui.h"
    cpp_p = work_dir / "bootable/recovery/recovery_ui/screen_ui.cpp"
    if not hdr_p.is_file() or not cpp_p.is_file():
        fail("Missing bootable/recovery/recovery_ui screen_ui.h or screen_ui.cpp!")

    hdr = hdr_p.read_text(encoding="utf-8")
    if "batt_telemetry_str_" not in hdr:
        h_tgt = "  int32_t batt_capacity_;\n  bool charging_;\n"
        h_rep = (
            "  int32_t batt_capacity_;\n"
            "  bool charging_;\n"
            "  std::string batt_telemetry_str_;\n"
            "  std::string datetime_str_;\n"
            "  int32_t tz_offset_sec_{ 19800 };\n"
        )
        if h_tgt not in hdr:
            fail("screen_ui.h batt_capacity_/charging_ declaration mismatch!")
        hdr_p.write_text(hdr.replace(h_tgt, h_rep, 1), encoding="utf-8", newline="\n")
        print("[AUTO-HEAL RECOVERY UI] Updated screen_ui.h with real-time telemetry fields.")

    cpp = cpp_p.read_text(encoding="utf-8")
    ui_marker = "R5X_REALTIME_TOP_TELEMETRY_V2"
    if ui_marker in cpp:
        print("[RECOVERY UI GATE] screen_ui.cpp real-time V2 top telemetry bar already active.")
        return

    # Upgrade V1 -> V2 in-place if workspace already had V1 applied
    if "R5X_REALTIME_TOP_TELEMETRY_V1" in cpp:
        old_fn_m = re.search(
            r"bool ReadRealtimeSysfsBattery\(int32_t\* cap_out, bool\* chg_out, std::string\* telem_out\) \{.*?\n\}\n\}  // namespace",
            cpp,
            flags=re.S,
        )
        if not old_fn_m:
            fail("Could not match V1 ReadRealtimeSysfsBattery for V2 upgrade in screen_ui.cpp!")
        v2_fn = """bool ReadRealtimeSysfsBattery(int32_t* cap_out, bool* chg_out, std::string* telem_out) {
  // R5X_REALTIME_TOP_TELEMETRY_V2
  // Query live hardware QG fuel-gauge & Oppo battery capacity (triggers qg_standalone_poll_soc live Coulomb+OCV update in Recovery!)
  int64_t bms_cap = -1, batt_cap = -1;
  bool has_bms = ReadSysfsInt64("/sys/class/power_supply/bms/real_capacity", &bms_cap) ||
                 ReadSysfsInt64("/sys/class/power_supply/bms/capacity", &bms_cap);
  bool has_batt = ReadSysfsInt64("/sys/class/power_supply/battery/capacity", &batt_cap);
  if (!has_bms && !has_batt) {
    return false;
  }
  int64_t cap = has_batt ? batt_cap : bms_cap;
  if (has_bms && bms_cap >= 0 && bms_cap <= 100) {
    cap = bms_cap;
  }
  if (cap < 0) cap = 0;
  if (cap > 100) cap = 100;
  *cap_out = static_cast<int32_t>(cap);

  std::string status_str;
  if (android::base::ReadFileToString("/sys/class/power_supply/battery/status", &status_str)) {
    status_str = android::base::Trim(status_str);
  }
  int64_t pc_on = 0, usb_on = 0, ac_on = 0, usb_pres = 0;
  ReadSysfsInt64("/sys/class/power_supply/pc_port/online", &pc_on);
  ReadSysfsInt64("/sys/class/power_supply/usb/online", &usb_on);
  ReadSysfsInt64("/sys/class/power_supply/usb/present", &usb_pres);
  ReadSysfsInt64("/sys/class/power_supply/ac/online", &ac_on);
  bool any_plugged = (pc_on > 0 || usb_on > 0 || usb_pres > 0 || ac_on > 0);
  bool is_full = (status_str == "Full") || (*cap_out >= 100 && any_plugged && status_str != "Discharging");
  bool is_chg = (status_str == "Charging") ||
                (!is_full && status_str != "Discharging" && any_plugged);
  *chg_out = is_chg || (is_full && any_plugged);

  const char* state_tag = is_full ? "FULL" : (*chg_out ? "CHG" : "BAT");
  int64_t v_uv = 0, t_tenths = 0, i_bms_ua = 0;
  bool has_v = (ReadSysfsInt64("/sys/class/power_supply/bms/voltage_now", &v_uv) && v_uv > 100000) ||
               (ReadSysfsInt64("/sys/class/power_supply/battery/voltage_now", &v_uv) && v_uv > 100000);
  bool has_t = ReadSysfsInt64("/sys/class/power_supply/bms/temp", &t_tenths) ||
               ReadSysfsInt64("/sys/class/power_supply/battery/temp", &t_tenths);
  bool has_i = ReadSysfsInt64("/sys/class/power_supply/bms/current_now", &i_bms_ua);

  if (has_v && has_t && has_i) {
    double volts = static_cast<double>(v_uv) / 1000000.0;
    int temp_c = static_cast<int>((t_tenths + (t_tenths >= 0 ? 5 : -5)) / 10);
    // In qpnp-qg, negative current_now (uA) means charging into the battery (+mA)
    int ma_net = static_cast<int>((-i_bms_ua) / 1000);
    *telem_out = android::base::StringPrintf("%d%% %s %+dmA %.2fV %dC", *cap_out, state_tag, ma_net, volts, temp_c);
  } else if (has_v && has_t) {
    double volts = static_cast<double>(v_uv) / 1000000.0;
    int temp_c = static_cast<int>((t_tenths + (t_tenths >= 0 ? 5 : -5)) / 10);
    *telem_out = android::base::StringPrintf("%d%% %s %.2fV %dC", *cap_out, state_tag, volts, temp_c);
  } else if (has_v) {
    double volts = static_cast<double>(v_uv) / 1000000.0;
    *telem_out = android::base::StringPrintf("%d%% %s %.2fV", *cap_out, state_tag, volts);
  } else {
    *telem_out = android::base::StringPrintf("%d%% %s", *cap_out, state_tag);
  }
  return true;
}
}  // namespace"""
        cpp = cpp[: old_fn_m.start()] + v2_fn + cpp[old_fn_m.end() :]
        cpp = cpp.replace("R5X_REALTIME_TOP_TELEMETRY_V1", "R5X_REALTIME_TOP_TELEMETRY_V2")
        cpp_p.write_text(cpp, encoding="utf-8", newline="\n")
        print("[AUTO-HEAL RECOVERY UI] Upgraded screen_ui.cpp V1 -> V2 live Coulomb+OCV battery % & mA telemetry!")
        return

    # 1. Add <sys/mount.h> and <android-base/file.h>
    if "#include <sys/mount.h>" not in cpp:
        cpp = cpp.replace("#include <sys/stat.h>\n", "#include <sys/mount.h>\n#include <sys/stat.h>\n", 1)
    if "#include <android-base/file.h>" not in cpp:
        cpp = cpp.replace(
            "#include <android-base/chrono_utils.h>\n",
            "#include <android-base/chrono_utils.h>\n#include <android-base/file.h>\n",
            1,
        )

    # 2. Inject real-time Qualcomm persist RTC wall-clock sync + direct sysfs battery telemetry helpers
    helpers = """
namespace {
// R5X_REALTIME_TOP_TELEMETRY_V2
constexpr int kTopTelemetryPadY = 20;
constexpr int kTopTelemetryExtraH = 34;

bool ReadSysfsInt64(const char* path, int64_t* out) {
  std::string content;
  if (!android::base::ReadFileToString(path, &content)) return false;
  content = android::base::Trim(content);
  if (content.empty()) return false;
  char* end = nullptr;
  errno = 0;
  long long v = strtoll(content.c_str(), &end, 10);
  if (errno != 0 || end == content.c_str()) return false;
  *out = static_cast<int64_t>(v);
  return true;
}

void SyncQualcommPersistWallClock(int32_t* tz_offset_out) {
  if (tz_offset_out != nullptr) {
    *tz_offset_out = android::base::GetIntProperty("ro.recovery.tz_offset_sec", 19800);
  }
  int64_t rtc_sec = 0;
  if (!ReadSysfsInt64("/sys/class/rtc/rtc0/since_epoch", &rtc_sec) || rtc_sec < 0) {
    rtc_sec = 0;
  }

  std::string time_dir;
  bool mounted_temp = false;
  const char* kTempPersist = "/tmp/.qcom_persist_ro";
  struct stat st {};
  if (stat("/mnt/vendor/persist/time", &st) == 0 && S_ISDIR(st.st_mode)) {
    time_dir = "/mnt/vendor/persist/time";
  } else if (stat("/persist/time", &st) == 0 && S_ISDIR(st.st_mode)) {
    time_dir = "/persist/time";
  } else {
    mkdir(kTempPersist, 0700);
    if (mount("/dev/block/bootdevice/by-name/persist", kTempPersist, "ext4",
              MS_RDONLY | MS_NOATIME, nullptr) == 0) {
      mounted_temp = true;
      time_dir = std::string(kTempPersist) + "/time";
    }
  }

  uint64_t best_ats_ms = 0;
  if (!time_dir.empty()) {
    int64_t persisted_tz = 0;
    std::string tz_file = time_dir + "/tz_offset_sec";
    if (tz_offset_out != nullptr && ReadSysfsInt64(tz_file.c_str(), &persisted_tz) &&
        persisted_tz >= -50400 && persisted_tz <= 50400) {
      *tz_offset_out = static_cast<int32_t>(persisted_tz);
    }
    const char* kCandidates[] = { "ats_2", "ats_1", "ats_12", "ats_13", "ats_15", "ats_16" };
    for (const char* name : kCandidates) {
      std::string p = time_dir + "/" + name;
      std::string raw;
      if (android::base::ReadFileToString(p, &raw) && raw.size() >= sizeof(uint64_t)) {
        uint64_t val = 0;
        memcpy(&val, raw.data(), sizeof(uint64_t));
        if (val > 1500000000000ULL && val < 4102444800000ULL) {
          if (strcmp(name, "ats_2") == 0) {
            best_ats_ms = val;
            break;
          }
          if (val > best_ats_ms) best_ats_ms = val;
        }
      }
    }
  }
  if (mounted_temp) {
    umount2(kTempPersist, MNT_DETACH);
  }

  if (best_ats_ms > 1500000000000ULL) {
    time_t target_utc = static_cast<time_t>(rtc_sec + static_cast<int64_t>(best_ats_ms / 1000ULL));
    time_t cur_utc = time(nullptr);
    if (cur_utc < 1700000000 || std::abs(static_cast<int64_t>(cur_utc) - static_cast<int64_t>(target_utc)) > 5) {
      struct timeval tv {};
      tv.tv_sec = target_utc;
      tv.tv_usec = 0;
      settimeofday(&tv, nullptr);
    }
  }
}

std::string FormatCurrentDateTimeExactSeconds(int32_t tz_offset_sec) {
  struct timeval tv {};
  gettimeofday(&tv, nullptr);
  time_t local_sec = tv.tv_sec + tz_offset_sec;
  struct tm tm_val {};
  gmtime_r(&local_sec, &tm_val);
  char buf[32];
  strftime(buf, sizeof(buf), "%Y-%m-%d %H:%M:%S", &tm_val);
  return std::string(buf);
}

bool ReadRealtimeSysfsBattery(int32_t* cap_out, bool* chg_out, std::string* telem_out) {
  // R5X_REALTIME_TOP_TELEMETRY_V2
  int64_t bms_cap = -1, batt_cap = -1;
  bool has_bms = ReadSysfsInt64("/sys/class/power_supply/bms/real_capacity", &bms_cap) ||
                 ReadSysfsInt64("/sys/class/power_supply/bms/capacity", &bms_cap);
  bool has_batt = ReadSysfsInt64("/sys/class/power_supply/battery/capacity", &batt_cap);
  if (!has_bms && !has_batt) {
    return false;
  }
  int64_t cap = has_batt ? batt_cap : bms_cap;
  if (has_bms && bms_cap >= 0 && bms_cap <= 100) {
    cap = bms_cap;
  }
  if (cap < 0) cap = 0;
  if (cap > 100) cap = 100;
  *cap_out = static_cast<int32_t>(cap);

  std::string status_str;
  if (android::base::ReadFileToString("/sys/class/power_supply/battery/status", &status_str)) {
    status_str = android::base::Trim(status_str);
  }
  int64_t pc_on = 0, usb_on = 0, ac_on = 0, usb_pres = 0;
  ReadSysfsInt64("/sys/class/power_supply/pc_port/online", &pc_on);
  ReadSysfsInt64("/sys/class/power_supply/usb/online", &usb_on);
  ReadSysfsInt64("/sys/class/power_supply/usb/present", &usb_pres);
  ReadSysfsInt64("/sys/class/power_supply/ac/online", &ac_on);
  bool any_plugged = (pc_on > 0 || usb_on > 0 || usb_pres > 0 || ac_on > 0);
  bool is_full = (status_str == "Full") || (*cap_out >= 100 && any_plugged && status_str != "Discharging");
  bool is_chg = (status_str == "Charging") ||
                (!is_full && status_str != "Discharging" && any_plugged);
  *chg_out = is_chg || (is_full && any_plugged);

  const char* state_tag = is_full ? "FULL" : (*chg_out ? "CHG" : "BAT");
  int64_t v_uv = 0, t_tenths = 0, i_bms_ua = 0;
  bool has_v = (ReadSysfsInt64("/sys/class/power_supply/bms/voltage_now", &v_uv) && v_uv > 100000) ||
               (ReadSysfsInt64("/sys/class/power_supply/battery/voltage_now", &v_uv) && v_uv > 100000);
  bool has_t = ReadSysfsInt64("/sys/class/power_supply/bms/temp", &t_tenths) ||
               ReadSysfsInt64("/sys/class/power_supply/battery/temp", &t_tenths);
  bool has_i = ReadSysfsInt64("/sys/class/power_supply/bms/current_now", &i_bms_ua);

  if (has_v && has_t && has_i) {
    double volts = static_cast<double>(v_uv) / 1000000.0;
    int temp_c = static_cast<int>((t_tenths + (t_tenths >= 0 ? 5 : -5)) / 10);
    int ma_net = static_cast<int>((-i_bms_ua) / 1000);
    *telem_out = android::base::StringPrintf("%d%% %s %+dmA %.2fV %dC", *cap_out, state_tag, ma_net, volts, temp_c);
  } else if (has_v && has_t) {
    double volts = static_cast<double>(v_uv) / 1000000.0;
    int temp_c = static_cast<int>((t_tenths + (t_tenths >= 0 ? 5 : -5)) / 10);
    *telem_out = android::base::StringPrintf("%d%% %s %.2fV %dC", *cap_out, state_tag, volts, temp_c);
  } else if (has_v) {
    double volts = static_cast<double>(v_uv) / 1000000.0;
    *telem_out = android::base::StringPrintf("%d%% %s %.2fV", *cap_out, state_tag, volts);
  } else {
    *telem_out = android::base::StringPrintf("%d%% %s", *cap_out, state_tag);
  }
  return true;
}
}  // namespace

"""
    anchor = "constexpr int kDefaultMarginHeight = 0;"
    if anchor not in cpp:
        fail("Could not find kDefaultMarginHeight anchor in screen_ui.cpp!")
    cpp = cpp.replace(anchor, helpers + anchor, 1)

    # 3. Ensure draw_foreground_locked also renders the top telemetry bar on non-menu screens
    fg_end = (
        "          DrawSurface(progress_bar_empty_.get(), pos, 0, width - pos, height, progress_x + pos,\n"
        "                      progress_y);\n"
        "        }\n"
        "      }\n"
        "    }\n"
        "  }\n"
        "}"
    )
    fg_rep = (
        "          DrawSurface(progress_bar_empty_.get(), pos, 0, width - pos, height, progress_x + pos,\n"
        "                      progress_y);\n"
        "        }\n"
        "      }\n"
        "    }\n"
        "  }\n"
        "  draw_battery_capacity_locked();\n"
        "}"
    )
    if fg_end not in cpp:
        fail("Could not match end of draw_foreground_locked in screen_ui.cpp!")
    cpp = cpp.replace(fg_end, fg_rep, 1)

    # 4. Shift menu logo down by top status bar height & omit left-side title_lines_ clutter
    old_menu_block = (
        "void ScreenRecoveryUI::draw_menu_and_text_buffer_locked(\n"
        "    const std::vector<std::string>& help_message) {\n"
        "  int y = margin_height_;\n"
        "\n"
        "  if (menu_) {\n"
        "    auto& logo = fastbootd_logo_enabled_ ? fastbootd_logo_ : default_logo;\n"
        "    auto logo_width = gr_get_width(logo.get());\n"
        "    auto logo_height = gr_get_height(logo.get());\n"
        "    auto centered_x = ScreenWidth() / 2 - logo_width / 2;\n"
        "    DrawSurface(logo.get(), 0, 0, logo_width, logo_height, centered_x, y);\n"
        "    y += logo_height;\n"
        "\n"
        "    if (!menu_->IsMain()) {\n"
        "      auto icon_w = gr_get_width(back_icon_.get());\n"
        "      auto icon_h = gr_get_height(back_icon_.get());\n"
        "      auto icon_x = centered_x / 2 - icon_w / 2;\n"
        "      auto icon_y = y - logo_height / 2 - icon_h / 2;\n"
        "      gr_blit(back_icon_sel_ && menu_->selection() == -1 ? back_icon_sel_.get() : back_icon_.get(),\n"
        "              0, 0, icon_w, icon_h, icon_x, icon_y);\n"
        "    }\n"
        "\n"
        "    int x = margin_width_ + kMenuIndent;\n"
        "    if (!title_lines_.empty()) {\n"
        "      SetColor(UIElement::INFO);\n"
        "      y += DrawTextLines(x, y, title_lines_);\n"
        "    }\n"
        "    y += menu_->DrawHeader(x, y);"
    )
    new_menu_block = (
        "void ScreenRecoveryUI::draw_menu_and_text_buffer_locked(\n"
        "    const std::vector<std::string>& help_message) {\n"
        "  const int top_bar_height = char_height_ + kTopTelemetryExtraH;\n"
        "  int y = margin_height_ + top_bar_height;\n"
        "\n"
        "  if (menu_) {\n"
        "    auto& logo = fastbootd_logo_enabled_ ? fastbootd_logo_ : default_logo;\n"
        "    auto logo_width = gr_get_width(logo.get());\n"
        "    auto logo_height = gr_get_height(logo.get());\n"
        "    auto centered_x = ScreenWidth() / 2 - logo_width / 2;\n"
        "    DrawSurface(logo.get(), 0, 0, logo_width, logo_height, centered_x, y);\n"
        "    y += logo_height;\n"
        "\n"
        "    if (!menu_->IsMain()) {\n"
        "      auto icon_w = gr_get_width(back_icon_.get());\n"
        "      auto icon_h = gr_get_height(back_icon_.get());\n"
        "      auto icon_x = centered_x / 2 - icon_w / 2;\n"
        "      auto icon_y = y - logo_height / 2 - icon_h / 2;\n"
        "      gr_blit(back_icon_sel_ && menu_->selection() == -1 ? back_icon_sel_.get() : back_icon_.get(),\n"
        "              0, 0, icon_w, icon_h, icon_x, icon_y);\n"
        "    }\n"
        "\n"
        "    int x = margin_width_ + kMenuIndent;\n"
        "    y += menu_->DrawHeader(x, y);"
    )
    if old_menu_block not in cpp:
        fail("Could not match draw_menu_and_text_buffer_locked in screen_ui.cpp!")
    cpp = cpp.replace(old_menu_block, new_menu_block, 1)

    # 5. Keep Back arrow touch hitbox in SelectMenu aligned with top_bar_height
    old_hit = (
        "      const static int icon_x = centered_x / 2 - icon_w / 2;\n"
        "      const static int icon_y = margin_height_ + logo_height / 2 - icon_h / 2;\n"
        "\n"
        "      if (point.x() >= icon_x && point.x() <= icon_x + icon_w &&\n"
        "          point.y() >= icon_y && point.y() <= icon_y + icon_h) {"
    )
    new_hit = (
        "      const int top_bar_height = char_height_ + kTopTelemetryExtraH;\n"
        "      const int icon_x = centered_x / 2 - icon_w / 2;\n"
        "      const int icon_y = margin_height_ + top_bar_height + logo_height / 2 - icon_h / 2;\n"
        "\n"
        "      if (point.x() >= icon_x - 12 && point.x() <= icon_x + icon_w + 12 &&\n"
        "          point.y() >= icon_y - 12 && point.y() <= icon_y + icon_h + 12) {"
    )
    if old_hit not in cpp:
        fail("Could not match SelectMenu back_icon hitbox in screen_ui.cpp!")
    cpp = cpp.replace(old_hit, new_hit, 1)

    # 6. Replace draw_battery_capacity_locked & BattMonitorThreadLoop with real-time 1 Hz top bar
    m = re.search(
        r"void ScreenRecoveryUI::draw_battery_capacity_locked\(\) \{.*?\nvoid ScreenRecoveryUI::ProgressThreadLoop\(\)",
        cpp,
        flags=re.S,
    )
    if not m:
        fail("Could not locate draw_battery_capacity_locked .. ProgressThreadLoop region in screen_ui.cpp!")

    new_batt_and_loop = """void ScreenRecoveryUI::draw_battery_capacity_locked() {
  const int top_bar_height = char_height_ + kTopTelemetryExtraH;
  const int y_bar = margin_height_ + kTopTelemetryPadY;
  const int pad_x = margin_width_ + 28;

  // Clear top telemetry bar background so 1 Hz clock & battery redraws are crisp on every screen
  gr_color(0, 0, 0, 255);
  gr_fill(0, margin_height_, ScreenWidth(), margin_height_ + top_bar_height - 2);
  gr_color(48, 58, 32, 255);
  gr_fill(margin_width_ + kMenuIndent, margin_height_ + top_bar_height - 3,
          ScreenWidth() - margin_width_ - kMenuIndent, margin_height_ + top_bar_height - 2);

  // TOP-LEFT: ONLY current local date and time down to the exact seconds (YYYY-MM-DD HH:MM:SS)
  std::string dt = datetime_str_.empty()
                       ? FormatCurrentDateTimeExactSeconds(tz_offset_sec_)
                       : datetime_str_;
  SetColor(UIElement::INFO);
  DrawTextLine(pad_x, y_bar, dt, true);

  if (is_battery_less) return;

  // TOP-RIGHT: Enhanced real-time battery telemetry + live color-coded vertical battery gauge
  std::string telem = batt_telemetry_str_;
  if (telem.empty()) {
    telem = android::base::StringPrintf("%d%% %s", batt_capacity_, charging_ ? "CHG" : "BAT");
  }

  int icon_x_base = ScreenWidth() - pad_x - char_width_;
  bool low_batt = (batt_capacity_ <= 15 && !charging_);
  SetColor(low_batt ? UIElement::BATTERY_LOW : UIElement::INFO);

  // Battery terminal cap
  int cap_x = icon_x_base + char_width_ / 3;
  int cap_y = y_bar;
  int cap_w = std::max(2, char_width_ / 3);
  int cap_h = std::max(2, char_height_ / 10);
  gr_fill(cap_x, cap_y, cap_x + cap_w, cap_y + cap_h);

  // Battery outer body
  int body_x = icon_x_base;
  int body_y = y_bar + cap_h;
  int body_w = char_width_;
  int body_h = char_height_ - cap_h;
  gr_fill(body_x, body_y, body_x + body_w, body_y + body_h);

  // Inner empty/filled gauge
  int in_pad = std::max(2, char_width_ / 6);
  int in_x = body_x + in_pad;
  int in_y = body_y + 2;
  int in_w = std::max(2, body_w - 2 * in_pad);
  int in_h = std::max(2, body_h - 4);
  int clamped_pct = std::max(0, std::min(100, batt_capacity_));
  int fill_h = (in_h * clamped_pct) / 100;

  gr_color(0, 0, 0, 255);
  if (in_h - fill_h > 0) {
    gr_fill(in_x, in_y, in_x + in_w, in_y + in_h - fill_h);
  }
  SetColor(low_batt ? UIElement::BATTERY_LOW : UIElement::INFO);
  if (fill_h > 0) {
    gr_fill(in_x, in_y + in_h - fill_h, in_x + in_w, in_y + in_h);
  }

  int text_x = icon_x_base - 8 - static_cast<int>(telem.size()) * char_width_;
  DrawTextLine(text_x, y_bar, telem, true);
}

// Redraw everything on the screen and flip the screen (make it visible).
// Should only be called with updateMutex locked.
void ScreenRecoveryUI::update_screen_locked() {
  draw_screen_locked();
  gr_flip();
}

// Updates only the progress bar, if possible, otherwise redraws the screen.
// Should only be called with updateMutex locked.
void ScreenRecoveryUI::update_progress_locked() {
  if (show_text || !pagesIdentical) {
    draw_screen_locked();  // Must redraw the whole screen
    pagesIdentical = true;
  } else {
    draw_foreground_locked();  // Draw only the progress bar and overlays
  }
  gr_flip();
}

void ScreenRecoveryUI::BattMonitorThreadLoop() {
  using aidl::android::hardware::health::BatteryStatus;
  using android::hardware::health::InitHealthdConfig;

  SyncQualcommPersistWallClock(&tz_offset_sec_);

  auto config = std::make_unique<healthd_config>();
  InitHealthdConfig(config.get());
  auto batt_monitor = std::make_unique<android::BatteryMonitor>();
  batt_monitor->init(config.get());

  while (!batt_monitor_thread_stopped_) {
    if (time(nullptr) < 1700000000) {
      SyncQualcommPersistWallClock(&tz_offset_sec_);
    }

    int32_t new_cap = batt_capacity_;
    bool new_chg = charging_;
    std::string new_telem;
    if (!ReadRealtimeSysfsBattery(&new_cap, &new_chg, &new_telem)) {
      auto charge_status = static_cast<BatteryStatus>(batt_monitor->getChargeStatus());
      new_chg = (charge_status == BatteryStatus::CHARGING);
      android::BatteryProperty prop {};
      if (batt_monitor->getProperty(android::BATTERY_PROP_CAPACITY, &prop) == android::OK) {
        new_cap = static_cast<int32_t>(prop.valueInt64);
      }
      new_telem = android::base::StringPrintf("%d%% %s", new_cap, new_chg ? "CHG" : "BAT");
    }
    std::string new_dt = FormatCurrentDateTimeExactSeconds(tz_offset_sec_);

    {
      std::lock_guard<std::mutex> lg(updateMutex);
      bool changed = (batt_capacity_ != new_cap) || (charging_ != new_chg) ||
                     (batt_telemetry_str_ != new_telem) || (datetime_str_ != new_dt);
      batt_capacity_ = new_cap;
      charging_ = new_chg;
      batt_telemetry_str_ = new_telem;
      datetime_str_ = new_dt;

      if (changed && is_graphics_available) {
        if (show_text || current_icon_ == NONE ||
            (current_icon_ != INSTALLING_UPDATE && current_icon_ != ERASING)) {
          update_screen_locked();
        }
      }
    }

    struct timeval tv_start {};
    gettimeofday(&tv_start, nullptr);
    for (int slice = 0; slice < 11 && !batt_monitor_thread_stopped_; ++slice) {
      std::this_thread::sleep_for(100ms);
      struct timeval tv_now {};
      gettimeofday(&tv_now, nullptr);
      if (tv_now.tv_sec != tv_start.tv_sec) {
        break;
      }
    }
  }
}

void ScreenRecoveryUI::ProgressThreadLoop()"""

    cpp = cpp[: m.start()] + new_batt_and_loop + cpp[m.end() :]
    cpp_p.write_text(cpp, encoding="utf-8", newline="\n")
    print("[AUTO-HEAL RECOVERY UI] Enhanced PixelOS Recovery with 1 Hz Top-Left Date/Time (exact seconds) & Top-Right Real-Time Battery Telemetry!")


def heal_cp4a_memory_budget_flag(work_dir: pathlib.Path) -> None:
    cp4a_dir = work_dir / "vendor/lineage/release/aconfig/cp4a/android.app"
    if (work_dir / "vendor/lineage/release/aconfig/cp4a").is_dir():
        cp4a_dir.mkdir(parents=True, exist_ok=True)
        flag_p = cp4a_dir / "memory_budgets_enabled_flag_values.textproto"
        content = (
            "flag_value {\n"
            '  package: "android.app"\n'
            '  name: "memory_budgets_enabled"\n'
            "  state: DISABLED\n"
            "  permission: READ_ONLY\n"
            "}\n"
        )
        if not flag_p.is_file() or flag_p.read_text(encoding="utf-8") != content:
            flag_p.write_text(content, encoding="utf-8", newline="\n")
            print("[AUTO-HEAL CP4A MEMORY BUDGET] Disabled android.app.memory_budgets_enabled for Linux 4.14 Direct Boot stability!")


def main() -> int:
    work_dir = pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else pathlib.Path.cwd()
    heal_camera_service(work_dir)
    heal_sensor_service(work_dir)
    heal_aaudio_tracker(work_dir)
    heal_recovery_realtime_ui(work_dir)
    heal_cp4a_memory_budget_flag(work_dir)
    print("[QPR2 BINDER FREEZE & RECOVERY REAL-TIME TELEMETRY GATE 100% PASSED]")
    return 0


if __name__ == "__main__":
    sys.exit(main())
