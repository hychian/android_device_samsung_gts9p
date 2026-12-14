#
# Copyright (C) 2024 The Android Open Source Project
# Copyright (C) 2024 SebaUbuntu's TWRP device tree generator
#
# SPDX-License-Identifier: Apache-2.0
#

LOCAL_PATH := device/samsung/gts9p

# Dynamic partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# QTI decryption (device/qcom/twrp-common: prepdecrypt, qseecomd, keymint, gatekeeper)
PRODUCT_PACKAGES += \
    qcom_decrypt

# A17 symbols for the LOS 24 vendor blobs (shim/; DT_NEEDED added by
# tools/extract-decrypt-blobs.sh)
PRODUCT_PACKAGES += \
    libx810_decrypt_shim
