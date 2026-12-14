# Android device tree for Samsung Galaxy Tab S9 (gts9p)

Kernel source for the prebuilt image [HERE](https://github.com/rainbowdashh/android_kernel_samsung_sm8550-q5q)

```
#
# Copyright (C) 2024 The Android Open Source Project
# Copyright (C) 2024 SebaUbuntu's TWRP device tree generator
#
# SPDX-License-Identifier: Apache-2.0
#
```

## Descifrado de /data (LineageOS 24 / Android 17) — base OrangeFox `fox_16.0`

Rama `x810-decrypt-fox16`. Descifra el FBE v2 + metadatos con claves envueltas
(`wrappedkey_v0`) de LineageOS 24 en la SM-X810.

- Necesita el manifiesto **OrangeFox `fox_16.0`** (incluye `device/qcom/twrp-common`
  y el `system/vold` de OrangeFox). Lunch: `twrp_gts9p-bp2a-eng`.
- Los binarios y librerías de vendor **no están en git**: antes de compilar,
  `tools/extract-decrypt-blobs.sh adb` (con la ROM arrancada) o
  `tools/extract-decrypt-blobs.sh dir <vendor>` los copia a `recovery/root`.
  Tienen que salir de la misma build de LineageOS que lleva la tablet.
- Servicios: qseecomd, QSEECom HIDL, KeyMint QTI + skeymint de Samsung,
  Gatekeeper 1.0 (mdfpp) y Weaver de `hermesd` (eSE S3K250A, `snvm.ko`).
  `hermesd` arranca cuando aparece `/data/vendor/gatekeeper` (tras las claves DE).
- `persist` y `efs` se montan en `/mnt/vendor/{persist,efs}` como en la ROM.
- Versión/parche `99.87.36` / `2099-12-31`: KeyMint exige un valor >= al de la ROM.
  El vold de OrangeFox escribe las claves "actualizadas" solo en `/tmp`.
- `ro.crypto.metadata_init_delete_all_keys.enabled=false` en el recovery (la ROM
  lo tiene a `true`; en el recovery podría borrar todas las claves de KeyMint).
- Tras compilar: `tools/extract-decrypt-blobs.sh check-out $OUT` comprueba que
  cada librería necesaria está en el ramdisk.
