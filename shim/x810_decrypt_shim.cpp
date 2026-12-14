/*
 * x810_decrypt_shim: symbols that the LineageOS 24 (Android 17) vendor blobs
 * copied into the recovery need, but that the fox_16.0 (Android 16) recovery
 * system libraries do not export. Bionic binds every symbol at load time, so a
 * single missing one makes dlopen()/exec fail for the whole chain
 * (qseecomd, keymint-service-qti, ...).
 *
 * tools/extract-decrypt-blobs.sh adds this library as DT_NEEDED (patchelf) to:
 *   libdmabufheap.so, libhardware_legacy.so  -> std::__1::__hash_memory
 *   libcppcose_rkp.so                        -> MLDSA87_* (BoringSSL A17)
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include <stddef.h>
#include <stdint.h>

#include <functional>

#define X810_EXPORT extern "C" __attribute__((visibility("default")))

/*
 * libc++ (A17) moved std::hash<string>'s body out of line into
 * std::__1::__hash_memory(const void*, size_t). Its implementation is
 * __murmur2_or_cityhash<size_t>, which the A16 headers still provide inline,
 * so the result is identical to the Android 17 libc++.so.
 */
X810_EXPORT size_t x810_hash_memory(const void* ptr, size_t len) noexcept
        __asm__("_ZNSt3__113__hash_memoryEPKvm");
size_t x810_hash_memory(const void* ptr, size_t len) noexcept {
    return std::__murmur2_or_cityhash<size_t>()(ptr, len);
}

/*
 * ML-DSA-87 is only used by libcppcose_rkp for Remote Key Provisioning, which
 * the recovery never does. BoringSSL convention: return 1 on success, 0 on
 * failure; these always fail.
 */
X810_EXPORT int MLDSA87_parse_public_key(void*, void*) { return 0; }
X810_EXPORT int MLDSA87_private_key_from_seed(void*, const uint8_t*, size_t) { return 0; }
X810_EXPORT int MLDSA87_sign(uint8_t*, const void*, const uint8_t*, size_t, const uint8_t*,
                             size_t) {
    return 0;
}
X810_EXPORT int MLDSA87_verify(const void*, const uint8_t*, size_t, const uint8_t*, size_t,
                               const uint8_t*, size_t) {
    return 0;
}
