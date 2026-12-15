#!/bin/bash
# extract-decrypt-blobs.sh - copy the LineageOS 24 vendor files that OrangeFox
# needs to decrypt /data on the SM-X810 into recovery/root. Nothing copied here
# is tracked by git (see .gitignore).
#
# Usage:
#   tools/extract-decrypt-blobs.sh adb             # from the running ROM, over adb
#   tools/extract-decrypt-blobs.sh dir <VENDOR>    # from a vendor tree, e.g. $OUT/vendor
#                                                  # or a mounted vendor.img
#   tools/extract-decrypt-blobs.sh check-out <OUT> # after the build: every NEEDED library and
#                                                  # every symbol present in the ramdisk?
#   tools/extract-decrypt-blobs.sh compare <VENDOR> # which files differ between a new
#                                                  # ROM build and the recovery? (copies nothing)
#   tools/extract-decrypt-blobs.sh clean           # remove the extracted files
#
# Take the files from the SAME LineageOS build that is installed on the tablet.
set -euo pipefail

TREE=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
ROOT=$TREE/recovery/root

# <path in vendor>:<destination in recovery/root>
REQUIRED=(
    # QSEE / TEE
    bin/qseecomd:system/bin/qseecomd
    bin/hw/vendor.qti.hardware.qseecom@1.0-service:system/bin/vendor.qti.hardware.qseecom@1.0-service
    lib64/hw/vendor.qti.hardware.qseecom@1.0-impl.so:vendor/lib64/hw/vendor.qti.hardware.qseecom@1.0-impl.so
    lib64/vendor.qti.hardware.qseecom@1.0.so:vendor/lib64/vendor.qti.hardware.qseecom@1.0.so
    lib64/libQSEEComAPI.so:vendor/lib64/libQSEEComAPI.so
    lib64/libdrmfs.so:vendor/lib64/libdrmfs.so
    lib64/libdiag.so:vendor/lib64/libdiag.so
    lib64/libspcom.so:vendor/lib64/libspcom.so
    lib64/libvmmem.so:vendor/lib64/libvmmem.so
    lib64/libminkdescriptor.so:vendor/lib64/libminkdescriptor.so
    lib64/libqcbor.so:vendor/lib64/libqcbor.so
    lib64/libsecril-client.so:vendor/lib64/libsecril-client.so
    lib64/libgpt.so:vendor/lib64/libgpt.so
    lib64/librpmb.so:vendor/lib64/librpmb.so
    lib64/libspl.so:vendor/lib64/libspl.so
    lib64/libssd.so:vendor/lib64/libssd.so
    lib64/libGPreqcancel.so:vendor/lib64/libGPreqcancel.so
    lib64/libGPreqcancel_svc.so:vendor/lib64/libGPreqcancel_svc.so
    lib64/libqisl.so:vendor/lib64/libqisl.so
    lib64/libdrmtime.so:vendor/lib64/libdrmtime.so
    lib64/libtime_genoff.so:vendor/lib64/libtime_genoff.so
    etc/gpfspath_oem_config.xml:vendor/etc/gpfspath_oem_config.xml
    # KeyMint (QTI service + Samsung skeymint)
    bin/hw/android.hardware.security.keymint-service-qti:system/bin/android.hardware.security.keymint-service-qti
    lib64/libskeymint10device.so:vendor/lib64/libskeymint10device.so
    lib64/libskeymint_cli.so:vendor/lib64/libskeymint_cli.so
    lib64/libkeymasterdeviceutils.so:vendor/lib64/libkeymasterdeviceutils.so
    lib64/vendor.samsung.hardware.keymint-V2-ndk.so:vendor/lib64/vendor.samsung.hardware.keymint-V2-ndk.so
    lib64/libcrypto-v33.so:vendor/lib64/libcrypto-v33.so
    lib64/libbase_shim.so:vendor/lib64/libbase_shim.so
    # SPU (SPSS) + StrongBox Keymaster 4.0 (needed by keymint spu_init, hwvault and keystore2)
    bin/sec_nvm:system/bin/sec_nvm
    bin/spdaemon:system/bin/spdaemon
    lib64/libmdmdetect.so:vendor/lib64/libmdmdetect.so
    bin/hw/android.hardware.keymaster@4.0-strongbox-service-qti:system/bin/android.hardware.keymaster@4.0-strongbox-service-qti
    lib64/libqtikeymaster4.so:vendor/lib64/libqtikeymaster4.so
    lib64/libkeymasterutils.so:vendor/lib64/libkeymasterutils.so
    # Gatekeeper (AOSP HIDL service + Samsung mdfpp HAL)
    bin/hw/android.hardware.gatekeeper@1.0-service:system/bin/android.hardware.gatekeeper@1.0-service
    lib64/hw/android.hardware.gatekeeper@1.0-impl.so:vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl.so
    lib64/hw/gatekeeper.mdfpp.so:vendor/lib64/hw/gatekeeper.mdfpp.so
    # Weaver (hermesd + S3K250A eSE)
    bin/hermesd:system/bin/hermesd
    lib64/libhermes_bdbridge.so:vendor/lib64/libhermes_bdbridge.so
    lib64/libhermes_cred.so:vendor/lib64/libhermes_cred.so
    lib64/libese-grdg.so:vendor/lib64/libese-grdg.so
    lib64/libhwvault.so:vendor/lib64/libhwvault.so
    lib64/libshctrl.so:vendor/lib64/libshctrl.so
    lib64/vendor.samsung.hardware.security.hermes-V1-ndk.so:vendor/lib64/vendor.samsung.hardware.security.hermes-V1-ndk.so
    lib64/vendor.samsung.hardware.security.drk-V1-ndk.so:vendor/lib64/vendor.samsung.hardware.security.drk-V1-ndk.so
    lib64/vendor.samsung.hardware.security.drk@2.0.so:vendor/lib64/vendor.samsung.hardware.security.drk@2.0.so
    etc/secnvm/k250a_47000301_0.img:vendor/etc/secnvm/k250a_47000301_0.img
    etc/secnvm/k250a_47000305_c.img:vendor/etc/secnvm/k250a_47000305_c.img
    etc/secnvm/k250a_47000306_1.img:vendor/etc/secnvm/k250a_47000306_1.img
)

# AOSP libraries the blobs above link against. LineageOS builds them into
# /vendor/lib64; take the ROM's copies so the blobs run against the same
# versions as in Android. Missing ones are reported and may be provided by the
# recovery's own /system/lib64 (check-out tells).
OPTIONAL=(
    lib64/android.hardware.gatekeeper@1.0.so
    lib64/android.hardware.keymaster@4.0.so
    lib64/android.hardware.keymaster@4.1.so
    lib64/android.hardware.security.keymint-V2-ndk.so
    lib64/android.hardware.security.rkp-V3-ndk.so
    lib64/android.hardware.security.secureclock-V1-ndk.so
    lib64/android.hardware.security.sharedsecret-V1-ndk.so
    lib64/android.hardware.weaver@1.0.so
    lib64/android.hidl.allocator@1.0.so
    lib64/android.hidl.memory@1.0.so
    lib64/libhidlmemory.so
    lib64/libdmabufheap.so
    lib64/libion.so
    lib64/libkeymaster_portable.so
    lib64/libpuresoftkeymasterdevice.so
    lib64/libkeymaster4support.so
    lib64/libkeymaster4_1support.so
    lib64/libcppbor.so
    lib64/libjsoncpp.so
    lib64/libhardware_legacy.so
    # second level (NEEDED by the AOSP libraries above)
    lib64/android.hardware.keymaster@3.0.so
    lib64/android.hidl.memory.token@1.0.so
    lib64/android.system.suspend-V1-ndk.so
    lib64/libaconfig_storage_read_api_cc.so
    lib64/libcppcose_rkp.so
    lib64/libkeymaster_messages.so
    lib64/libsoft_attestation_cert.so
    lib64/server_configurable_flags.so
)

die() { echo "ERROR: $*" >&2; exit 1; }

fetch() { # <mode> <src> <vendor-relative path> <dest file>
    local mode=$1 src=$2 rel=$3 dst=$4
    mkdir -p "$(dirname "$dst")"
    if [ "$mode" = adb ]; then
        adb pull "/vendor/$rel" "$dst" >/dev/null 2>&1
    else
        [ -f "$src/$rel" ] && cp -f "$src/$rel" "$dst"
    fi
}

do_extract() {
    local mode=$1 src=${2:-}
    if [ "$mode" = adb ]; then
        command -v adb >/dev/null || die "adb not found"
        adb get-state >/dev/null 2>&1 || die "no device over adb (boot LineageOS, enable USB debugging)"
        local fp
        fp=$(adb shell getprop ro.lineage.version | tr -d '\r')
        echo "Device: LineageOS ${fp:-?} / $(adb shell getprop ro.build.version.security_patch | tr -d '\r')"
    else
        if [ ! -d "$src/bin" ] || [ ! -d "$src/lib64" ]; then
            die "$src does not look like a vendor tree (bin/, lib64/)"
        fi
    fi

    local e rel dst miss=0
    for e in "${REQUIRED[@]}"; do
        rel=${e%%:*}; dst=$ROOT/${e#*:}
        if fetch "$mode" "$src" "$rel" "$dst" && [ -s "$dst" ]; then
            echo "  ok   $rel"
        else
            rm -f "$dst"; echo "  MISS $rel"; miss=$((miss + 1))
        fi
    done
    for rel in "${OPTIONAL[@]}"; do
        dst=$ROOT/vendor/$rel
        if fetch "$mode" "$src" "$rel" "$dst" && [ -s "$dst" ]; then
            echo "  ok   $rel (aosp)"
        else
            rm -f "$dst"; echo "  --   $rel (aosp, not in vendor; recovery must provide it)"
        fi
    done
    chmod 0755 "$ROOT"/system/bin/qseecomd "$ROOT"/system/bin/hermesd \
        "$ROOT"/system/bin/sec_nvm "$ROOT"/system/bin/spdaemon \
        "$ROOT"/system/bin/android.hardware.* "$ROOT"/system/bin/vendor.qti.* 2>/dev/null || true
    [ "$miss" -eq 0 ] || die "$miss required file(s) missing: decryption will not work"
    do_fixups
    echo "Done. Files are ignored by git; run 'git status --ignored' to see them."
}

# Blobs (Android 17) that use symbols the Android 16 recovery libs lack: link
# them against shim/libx810_decrypt_shim.so, which provides those symbols.
SHIM=libx810_decrypt_shim.so
FIXUPS=(
    vendor/lib64/libdmabufheap.so      # std::__1::__hash_memory (libc++ A17)
    vendor/lib64/libhardware_legacy.so # std::__1::__hash_memory (libc++ A17)
    vendor/lib64/libcppcose_rkp.so     # MLDSA87_* (BoringSSL A17)
)

do_fixups() {
    command -v patchelf >/dev/null || die "patchelf not found (e.g. 'uv tool install patchelf')"
    local f
    for f in "${FIXUPS[@]}"; do
        [ -f "$ROOT/$f" ] || continue
        if patchelf --print-needed "$ROOT/$f" | grep -qx "$SHIM"; then
            echo "  fix  $f (already)"
        else
            patchelf --add-needed "$SHIM" "$ROOT/$f" && echo "  fix  $f (+$SHIM)"
        fi
    done
}

do_check_out() {
    local out=${1:-}
    local r=$out/recovery/root
    [ -d "$r/system/bin" ] || die "usage: $0 check-out <OUT> (e.g. out/target/product/gts9p)"
    local f n bad=0
    for f in "$r"/system/bin/qseecomd "$r"/system/bin/hermesd "$r"/system/bin/sec_nvm \
             "$r"/system/bin/spdaemon "$r"/system/bin/android.hardware.* \
             "$r"/system/bin/vendor.qti.* "$r"/vendor/lib64/*.so "$r"/vendor/lib64/hw/*.so; do
        [ -f "$f" ] || continue
        for n in $(readelf -d "$f" 2>/dev/null | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p'); do
            # bionic may live in system/lib64/bootstrap or an apex dir: look anywhere
            if [ -z "$(find "$r" -name "$n" -print -quit 2>/dev/null)" ]; then
                echo "MISSING $n  <- ${f#"$r"/}"; bad=$((bad + 1))
            fi
        done
    done
    if [ "$bad" -ne 0 ]; then die "check-out: $bad missing"; fi
    echo "check-out: every NEEDED library is in the ramdisk"
    # Symbols too: a newer LineageOS can need libc++/BoringSSL symbols that the
    # Android 16 recovery lacks (that is why the shim exists).
    python3 -I "$TREE/tools/check-decrypt-symbols.py" "$out" || die "check-out: unresolved symbols"
}

# After a new LineageOS build: does the recovery need new decrypt files?
# Exit 0 = identical, 1 = something changed (re-extract with "dir" and rebuild).
do_compare() {
    local src=$1 e rel dst n_same=0 n_diff=0 n_gone=0
    [ -d "$src/bin" ] && [ -d "$src/lib64" ] || die "$src does not look like a vendor tree (bin/, lib64/)"
    cmp_one() { # <vendor-relative> <recovery/root-relative>
        local a=$src/$1 b=$ROOT/$2
        if [ ! -f "$a" ]; then
            [ -f "$b" ] && { echo "  GONE $1 (not in the new vendor)"; n_gone=$((n_gone + 1)); }
            return 0
        fi
        if [ ! -f "$b" ]; then echo "  NEW  $1 (recovery has none)"; n_diff=$((n_diff + 1)); return 0; fi
        # libs patched by do_fixups differ by the added NEEDED: compare without it
        if printf '%s\n' "${FIXUPS[@]}" | grep -qx "$2"; then
            local t; t=$(mktemp); cp -f "$a" "$t"
            command -v patchelf >/dev/null && patchelf --add-needed "$SHIM" "$t"
            if cmp -s "$t" "$b"; then n_same=$((n_same + 1)); else echo "  DIFF $1"; n_diff=$((n_diff + 1)); fi
            rm -f "$t"; return 0
        fi
        if cmp -s "$a" "$b"; then n_same=$((n_same + 1)); else echo "  DIFF $1"; n_diff=$((n_diff + 1)); fi
    }
    for e in "${REQUIRED[@]}"; do cmp_one "${e%%:*}" "${e#*:}"; done
    for rel in "${OPTIONAL[@]}"; do cmp_one "$rel" "vendor/$rel"; done
    echo "compare: $n_same identical, $n_diff changed/new, $n_gone gone"
    if [ $((n_diff + n_gone)) -ne 0 ]; then
        echo "-> re-extract: $0 dir $src ; rebuild the recovery ; check-out"
        return 1
    fi
}

do_clean() {
    local e
    for e in "${REQUIRED[@]}"; do rm -f "$ROOT/${e#*:}"; done
    for e in "${OPTIONAL[@]}"; do rm -f "$ROOT/vendor/$e"; done
    rmdir "$ROOT"/vendor/etc/secnvm "$ROOT"/vendor/lib64/hw "$ROOT"/vendor/lib64 2>/dev/null || true
    echo "Cleaned."
}

case "${1:-}" in
    adb) do_extract adb ;;
    dir) [ -n "${2:-}" ] || die "usage: $0 dir <VENDOR>"; do_extract dir "$(readlink -f "$2")" ;;
    check-out) do_check_out "${2:-}" ;;
    compare) [ -n "${2:-}" ] || die "usage: $0 compare <VENDOR>"; do_compare "$(readlink -f "$2")" ;;
    clean) do_clean ;;
    *) sed -n '2,15p' "$0"; exit 1 ;;
esac
