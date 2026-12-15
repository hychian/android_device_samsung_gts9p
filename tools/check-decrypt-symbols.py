#!/usr/bin/env python3
"""check-decrypt-symbols.py <OUT>: undefined symbols of the decrypt stack.

The decrypt libraries come from LineageOS 24 (Android 17) while the recovery is
Android 16. A newer LineageOS can make them use a symbol (libc++, BoringSSL,
libbase...) that no library in the ramdisk defines. The build does not notice
and decryption only fails on the tablet when the dynamic linker gives up.

For each decrypt executable, and for each library in vendor/lib64 (most are
dlopen()ed, so they get their own lookup group), this walks the DT_NEEDED tree
with the recovery search path (vendor/lib64, vendor/lib64/hw, system/lib64) and
reports strong undefined symbols that nothing in that tree defines. linker64 is
always counted (it provides the dl* and __loader_* symbols).

Exit status 1 if anything is missing. Fix by adding the symbol to
shim/libx810_decrypt_shim and listing the library in FIXUPS of
extract-decrypt-blobs.sh.
"""
import glob
import os
import re
import subprocess
import sys

SEARCH = ["vendor/lib64", "vendor/lib64/hw", "system/lib64"]
EXES = ["qseecomd", "hermesd", "sec_nvm", "spdaemon", "android.hardware.*", "vendor.qti.*"]
_cache_needed, _cache_def, _cache_undef = {}, {}, {}


def run(args):
    # A failing nm/readelf (e.g. a binutils without aarch64 support) would look
    # like "no symbols" and hide real problems: stop instead.
    p = subprocess.run(args, capture_output=True, text=True, check=False)
    if p.returncode != 0 and "no symbols" not in p.stderr:
        sys.exit(f"check-symbols: {' '.join(args)} failed: {p.stderr.strip()}")
    return p.stdout


def needed(path):
    if path not in _cache_needed:
        out = run(["readelf", "-d", path])
        _cache_needed[path] = re.findall(r"Shared library: \[(.*?)\]", out)
    return _cache_needed[path]


def strip_ver(sym):
    return sym.split("@", 1)[0]


def defined(path):
    if path not in _cache_def:
        out = run(["nm", "-D", "--defined-only", path])
        _cache_def[path] = {strip_ver(l.split()[-1]) for l in out.splitlines() if l.strip()}
    return _cache_def[path]


def undefined(path):
    if path not in _cache_undef:
        out = run(["nm", "-D", "--undefined-only", path])
        syms = set()
        for l in out.splitlines():
            parts = l.split()
            if len(parts) >= 2 and parts[-2] == "U":  # 'w'/'v' = weak: may stay unresolved
                syms.add(strip_ver(parts[-1]))
        _cache_undef[path] = syms
    return _cache_undef[path]


def find_lib(root, name):
    for d in SEARCH:
        p = os.path.join(root, d, name)
        if os.path.isfile(p):
            return p
    for dirpath, _, files in os.walk(root):  # bionic may sit in bootstrap/ or an apex dir
        if name in files:
            return os.path.join(dirpath, name)
    return None


def closure(root, start):
    seen, order, missing = {start}, [start], []
    i = 0
    while i < len(order):
        for n in needed(order[i]):
            p = find_lib(root, n)
            if p is None:
                missing.append(n)
            elif p not in seen:
                seen.add(p)
                order.append(p)
        i += 1
    return order, missing


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__.split("\n")[0])
    root = os.path.join(sys.argv[1], "recovery", "root")
    if not os.path.isdir(os.path.join(root, "system", "bin")):
        sys.exit(f"no {root}/system/bin")
    linker = os.path.join(root, "system", "bin", "linker64")
    linker_syms = defined(linker) if os.path.isfile(linker) else set()

    roots = []
    for pat in EXES:
        roots += glob.glob(os.path.join(root, "system", "bin", pat))
    roots += glob.glob(os.path.join(root, "vendor", "lib64", "*.so"))
    roots += glob.glob(os.path.join(root, "vendor", "lib64", "hw", "*.so"))

    bad = 0
    for r in sorted(set(roots)):
        libs, miss_libs = closure(root, r)
        provided = set(linker_syms)
        for l in libs:
            provided |= defined(l)
        lost = set()
        for l in libs:
            lost |= undefined(l) - provided
        rel = os.path.relpath(r, root)
        for n in miss_libs:
            print(f"MISSING LIB {n}  <- {rel}")
            bad += 1
        for s in sorted(lost):
            print(f"MISSING SYM {s}  <- {rel}")
            bad += 1
    if bad:
        print(f"check-symbols: {bad} unresolved (see the header of this script)")
        sys.exit(1)
    print(f"check-symbols: {len(set(roots))} roots, every strong symbol resolves")


if __name__ == "__main__":
    main()
