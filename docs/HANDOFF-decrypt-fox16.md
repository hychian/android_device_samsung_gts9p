# Traspaso: descifrado de /data (LineageOS 24) con OrangeFox fox_16.0

Contexto para la sesión de Claude Code en la PC. Rama: `x810-decrypt-fox16` (basada en `x810` @ 580ef5c, sin tocar `x810`).

## Objetivo
La OrangeFox R12 actual (fox_12.1) muestra "No crypto support was compiled into this build".
Hay que compilar sobre **fox_16.0** con crypto para descifrar /data de LineageOS 24 (Android 17).

## Datos medidos en la tablet (LOS 24, 20261212)
- Android 17, security patch 2026-12-01, vendor patch 2026-01-01.
- /data: FBE v2 + metadata encryption, `wrappedkey_v0` (inlinecrypt, claves envueltas QTI).
  `/metadata/vold/metadata_encryption/key` existe.
- Servicios:
  - KeyMint AIDL `keymint-service-qti` (con extensiones Samsung ISehKeyMint*), SecureClock y SharedSecret.
  - Gatekeeper@1.0 HIDL con `gatekeeper.mdfpp.so`.
  - **Weaver@1.0 HIDL servido por `/vendor/bin/hermesd`** (eSE S3K250A, `/dev/k250a`).
  - qseecom@1.0 HIDL más qseecomd.
- No existe `/dev/qseecom`; solo `/dev/smcinvoke`.
- Montajes: persist (sda5) en `/mnt/vendor/persist`; `by-name/efs` en `/mnt/vendor/efs`; `sec_efs` en `/efs`.
- hermesd guarda su estado en `/data/vendor/gatekeeper`, que solo existe después de que vold desbloquee las claves DE.

## Decisiones de diseño (ya en la rama)
| Cambio | Motivo |
|---|---|
| `PLATFORM_SECURITY_PATCH := 2099-12-31` y `PLATFORM_VERSION := 99.87.36` | KeyMint rechaza un patch menor que el del blob. El vold de OrangeFox escribe los blobs actualizados solo en `/tmp/keymaster_key_blob/`, así que no toca /data. |
| `ro.crypto.metadata_init_delete_all_keys.enabled=false` (en system.prop y también en el rc) | La ROM lo pone a true. En recovery podría llamar a `deleteAllKeys()` y **destruir las claves**. |
| `ro.hardware.gatekeeper=mdfpp` | Hace que gatekeeper@1.0-impl cargue `gatekeeper.mdfpp.so`. |
| fstab /metadata y /data idénticos a `fstab.qcom` de la ROM | Opciones de cifrado exactas. |
| `qcom_decrypt` + `BOARD_USES_QCOM_FBE_DECRYPTION` + import de `init.recovery.qcom_decrypt.rc` | Flujo de twrp-common: prepdecrypt, luego qseecomd, luego keymint y gatekeeper. |
| `init.recovery.x810-decrypt.rc` | Monta persist y efs; arranca qseecom@1.0-service y hermesd (Weaver) cuando `vendor.sys.listeners.registered=true`. |
| `x810-hermesd-wait` | Espera a que exista `/data/vendor/gatekeeper` (300 s como máximo) y luego hace exec de hermesd. |
| `vendor/etc/vintf/manifest/x810-weaver.xml` | Declara Weaver@1.0 para que vold lo encuentre. |
| `system_dlkm` en la lista de particiones dinámicas | Existe en super en LOS 24. |
| Lunch `twrp_gts9p-bp2a-eng` | Nomenclatura de fox_16.0. |

## Blobs
- Están en el repo **privado** `hychian/x810-firmware-private`, rama `ccr-1b40b1b6-q2fkmz`, carpeta `orangefox-gts9p-decrypt/vendor/`: 62 archivos con su SHA256SUMS.
- Son las copias de la ROM, ya parcheadas por su extract-files: libcrypto-v33, libbase_shim, libcppbor, rkp-V3.
  **No** uses las del repo vendor público: 6 difieren.
- `tools/extract-decrypt-blobs.sh dir <vendor>` los copia a `recovery/root/` (`system/bin`, `vendor/lib64[/hw]`, `vendor/etc/secnvm`).
  Están en `.gitignore`, así que nunca se suben al fork público.
- Si la tablet tiene otro build de LOS 24, extráelos con `tools/extract-decrypt-blobs.sh adb`.
- Ya verificado: el cierre de NEEDED converge. Solo faltan libs core del sistema, y esas las aporta el recovery.

## Sin verificar (hay que comprobarlo en la PC o en el dispositivo)
1. Que compile en fox_16.0. La sintaxis de los rc no se validó con host_init_verifier.
2. Compatibilidad de símbolos entre las libs vendor de A17 y las libs de sistema del recovery A16. Usa `ldcheck` si está disponible.
3. Que el kernel prebuilt 5.15.94 funcione con los blobs de LOS 24 (smcinvoke y qseecom heaps).
4. Que hermesd funcione en recovery: SELinux con `u:r:recovery:s0`, socket `hermes_secnvm`, y si su `waitForService` del AIDL DRK bloquea o no.
5. Soporte de synthetic password / Weaver de Android 17 en el vold de fox_16.0.
6. Tamaño de `recovery.img` ≤ 109576192 bytes.

## COMANDOS PARA LA PC
Sin flasheo: eso lo decides tú.
```bash
# 1) Fuente fox_16.0 (dentro de la distrobox aosp-builder-x810)
git clone https://gitlab.com/OrangeFox/sync.git ~/fox-sync && cd ~/fox-sync
./orangefox_sync.sh --branch 16.0 --path /var/mnt/x810-dev/lineage/recovery-orangefox/fox_16.0

# 2) Device tree (rama nueva)
cd /var/mnt/x810-dev/lineage/recovery-orangefox
git clone -b x810-decrypt-fox16 https://github.com/hychian/android_device_samsung_gts9p.git device_gts9p_fox16
ln -sfn "$PWD/device_gts9p_fox16" fox_16.0/device/samsung/gts9p

# 3) Blobs (repo privado) dentro del árbol
git clone -b ccr-1b40b1b6-q2fkmz https://github.com/hychian/x810-firmware-private.git
(cd x810-firmware-private/orangefox-gts9p-decrypt && sha256sum -c --quiet SHA256SUMS && echo OK)
device_gts9p_fox16/tools/extract-decrypt-blobs.sh dir \
  "$PWD/x810-firmware-private/orangefox-gts9p-decrypt/vendor"

# 4) Compilar (ajusta build-orangefox-x810.sh: ruta fox_16.0 y el lunch nuevo).
#    Si el script copia el árbol con git, usa rsync/cp para no perder los blobs ignorados.
cd fox_16.0 && source build/envsetup.sh
export FOX_BUILD_DEVICE=gts9p ALLOW_MISSING_DEPENDENCIES=true
lunch twrp_gts9p-bp2a-eng && mka adbd recoveryimage

# 5) Verificar la imagen
ls -l "$OUT/recovery.img"            # debe ser <= 109576192
../device_gts9p_fox16/tools/extract-decrypt-blobs.sh check-out "$OUT"
grep -E 'SECURITY_PATCH|metadata_init_delete|gatekeeper' "$OUT/recovery/root/prop.default"
ls "$OUT/recovery/root/system/bin/"{hermesd,qseecomd,x810-hermesd-wait}

# 6) Después de arrancar el recovery (tú decides cómo flashear), recoger logs:
adb shell getprop | grep -E 'crypto|listeners|hermesd|prepdecrypt'
adb shell dmesg | grep -iE 'x810|hermes|qseecom|keymint|weaver' > dmesg.txt
adb pull /tmp/recovery.log
adb shell logcat -d > logcat.txt
```

## Resultado de la compilación en la PC (2026-12-14)
Compila en fox_16.0 (`twrp_gts9p-bp2a-eng`). Cambios respecto a 8d2c57b:
- `FOX_USE_NANO_EDITOR` quitado: es obsoleto en fox_16.0 y corta el build.
- `TW_EXTRA_LANGUAGES` desactivado: la fuente CJK (`wqy-microhei`, 4,9 MB) hacía que
  recovery.img pesara 111140864 > 109506560. El español solo viene en extra-languages,
  así que `es-ES.xml` va en `recovery/root/twres/languages/` (usa Roboto, de common/).
  El kernel solo descomprime gzip/lz4/zstd (`CONFIG_RD_XZ`/`RD_LZMA` no están), y AOSP no
  ofrece zstd para el ramdisk, así que comprimir más no era opción.
- **Shim `libx810_decrypt_shim`** (`shim/`): con el orden real de búsqueda
  (`LD_LIBRARY_PATH=/vendor/lib64:…:/system/lib64`), tres blobs A17 tenían símbolos sin
  resolver contra las libs A16 del recovery. Como bionic enlaza todo al cargar, eso
  tumbaba qseecomd/keymint:
  - `libdmabufheap.so`, `libhardware_legacy.so` → `std::__1::__hash_memory` (libc++ A17).
    El shim lo implementa con `__murmur2_or_cityhash`, igual que libc++.
  - `libcppcose_rkp.so` → `MLDSA87_*` (BoringSSL A17). Son stubs que devuelven 0 (fallo);
    solo los usa RKP.
  `tools/extract-decrypt-blobs.sh` añade `DT_NEEDED libx810_decrypt_shim.so` con patchelf
  (`uv tool install patchelf`).
- Comprobación de símbolos (nm/readelf, orden vendor→system) sobre los 316 ELF del ramdisk:
  solo quedan sin resolver `system/lib64/libsoftkeymasterdevice.so` y
  `system/lib64/libpuresoftkeymasterdevice.so` (copias A16 que nadie carga; la de vendor
  tiene prioridad).
- Los puntos 3 a 5 de "Sin verificar" siguen pendientes de probar en el dispositivo.
