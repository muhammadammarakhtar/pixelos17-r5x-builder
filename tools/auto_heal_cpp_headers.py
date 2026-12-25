#!/usr/bin/env python3
"""
Zero-Quota Autonomous C++23 / C++26 Modularized Header Self-Healer for AOSP HALs.
Operates in two modes at 0 LLM token cost inside the build VM:
  1. Proactive Pre-Flight Mode: scans device/realme/r5x C++ sources for missing modularized
     libc++ headers (<mutex>, <condition_variable>, <cstdint>, <cstring>, <algorithm>, <functional>).
  2. Reactive Siso-Log Mode (--from-siso <siso_output>): parses actual Clang compile failures
     across ANY repo in the tree, injects the exact missing standard C++ header, and returns 0
     when at least one file was healed so Stage 5 can immediately auto-retry `m` in-VM!
"""
import pathlib
import re
import sys

SYMBOL_TO_HEADER = [
    (r"\bstd::(?:mutex|lock_guard|unique_lock|scoped_lock|recursive_mutex|once_flag|call_once)\b", "mutex"),
    (r"\bstd::condition_variable(?:_any)?\b", "condition_variable"),
    (r"\bstd::(?:function|bind|ref|cref)\b", "functional"),
    (r"\bstd::(?:sort|find|find_if|min|max|clamp|transform|count_if|any_of|all_of)\b", "algorithm"),
    (r"\b(?:uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t|uintptr_t)\b", "cstdint"),
    (r"\b(?:memcpy|memset|memcmp|memmove|strlen|strncmp|strncpy|strerror)\b", "cstring"),
]

SISO_ERROR_PATTERNS = [
    (re.compile(r"no (?:member|template) named '(?:mutex|lock_guard|unique_lock|scoped_lock|recursive_mutex|once_flag|call_once)' in namespace 'std'"), "mutex"),
    (re.compile(r"no (?:member|template) named 'condition_variable(?:_any)?' in namespace 'std'"), "condition_variable"),
    (re.compile(r"no (?:member|template) named '(?:function|bind)' in namespace 'std'"), "functional"),
    (re.compile(r"no (?:member|template) named '(?:sort|find|find_if|clamp|transform|any_of|all_of)' in namespace 'std'"), "algorithm"),
    (re.compile(r"no (?:member|template) named 'array' in namespace 'std'"), "array"),
    (re.compile(r"no (?:member|template) named '(?:optional|nullopt)' in namespace 'std'"), "optional"),
    (re.compile(r"unknown type name 'u?int(?:8|16|32|64|ptr)_t'"), "cstdint"),
    (re.compile(r"use of undeclared identifier '(?:memcpy|memset|memcmp|memmove|strlen|strncmp|strncpy|strerror)'"), "cstring"),
]

INCLUDE_RE_CACHE = {}


def has_header(text: str, hdr: str) -> bool:
    rx = INCLUDE_RE_CACHE.get(hdr)
    if rx is None:
        rx = re.compile(rf"^\s*#\s*include\s*<{re.escape(hdr)}>", re.MULTILINE)
        INCLUDE_RE_CACHE[hdr] = rx
    return bool(rx.search(text))


def inject_headers(fpath: pathlib.Path, headers: list[str]) -> bool:
    if not fpath.is_file():
        return False
    text = fpath.read_text(encoding="utf-8", errors="ignore")
    missing = [h for h in headers if not has_header(text, h)]
    if not missing:
        return False
    inc_block = "".join(f"#include <{h}>\n" for h in sorted(set(missing)))
    m = re.search(r"^\s*#\s*include\s*[<\"][^>\"]+[>\"]\s*$", text, re.MULTILINE)
    if m:
        new_text = text[: m.start()] + inc_block + text[m.start() :]
    else:
        new_text = inc_block + text
    fpath.write_text(new_text, encoding="utf-8", newline="\n")
    print(f"[AUTO-HEAL C++ HEADERS] Injected {', '.join('<'+h+'>' for h in missing)} into {fpath}")
    return True


def proactive_scan(work_dir: pathlib.Path) -> int:
    healed = 0
    dev_dir = work_dir / "device" / "realme" / "r5x"
    if not dev_dir.is_dir():
        return 0
    check_hdrs = [
        (re.compile(r"\bstd::(?:mutex|lock_guard|unique_lock|scoped_lock)\b"), "mutex"),
        (re.compile(r"\bstd::condition_variable\b"), "condition_variable"),
    ]
    for cpp in dev_dir.rglob("*.cpp"):
        txt = cpp.read_text(encoding="utf-8", errors="ignore")
        # Only proactively inject when neither direct nor obvious local header provides it, or for standalone utils
        needed = []
        for rx, hdr in check_hdrs:
            if rx.search(txt) and not has_header(txt, hdr):
                # Check same-stem local header if present
                h_twin = cpp.with_suffix(".h")
                if h_twin.is_file() and has_header(h_twin.read_text(encoding="utf-8", errors="ignore"), hdr):
                    continue
                needed.append(hdr)
        if needed and inject_headers(cpp, needed):
            healed += 1
    return healed


def heal_from_siso(work_dir: pathlib.Path, siso_file: pathlib.Path) -> int:
    if not siso_file.is_file():
        return 0
    content = siso_file.read_text(encoding="utf-8", errors="ignore")
    file_to_hdrs: dict[pathlib.Path, set[str]] = {}
    err_line_rx = re.compile(r"^([^\s:]+\.(?:cpp|cc|cxx|h|hpp)):\d+:\d+:\s+error:\s+(.+)$", re.MULTILINE)
    for m in err_line_rx.finditer(content):
        rel_path, err_msg = m.group(1), m.group(2)
        target = (work_dir / rel_path).resolve()
        for pat, hdr in SISO_ERROR_PATTERNS:
            if pat.search(err_msg):
                file_to_hdrs.setdefault(target, set()).add(hdr)
    healed = 0
    for fpath, hdrs in file_to_hdrs.items():
        if inject_headers(fpath, sorted(hdrs)):
            healed += 1
    return healed


def main() -> int:
    if len(sys.argv) >= 4 and sys.argv[2] == "--from-siso":
        work_dir = pathlib.Path(sys.argv[1]).resolve()
        siso_path = pathlib.Path(sys.argv[3]).resolve()
        healed = heal_from_siso(work_dir, siso_path)
        return 0 if healed > 0 else 1
    work_dir = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    proactive_scan(work_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
