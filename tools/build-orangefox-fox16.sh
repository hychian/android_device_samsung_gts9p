#!/bin/bash
# OrangeFox fox_16.0 + descifrado LOS24 para SM-X810 (gts9p). Ejecutar dentro de la distrobox aosp-builder-x810.
# Vive en device_gts9p_fox16/tools/; recovery-orangefox/build-orangefox-x810-fox16.sh es un enlace a este archivo.
# Estructura esperada: recovery-orangefox/{fox_16.0,device_gts9p_fox16,out-fox16}
set -euo pipefail

BASE="$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)"
FOX_DIR="$BASE/fox_16.0"
DEVICE_SRC="$BASE/device_gts9p_fox16"
OUTD="$BASE/out-fox16"
LOG="$BASE/orangefox-fox16-build.log"
DATE="$(date +%Y%m%d-%H%M)"   # con hora: dos builds del mismo día no se pisan
NAME="OrangeFox-R12-fox16-decrypt-gts9p-$DATE"

exec > >(tee -a "$LOG") 2>&1
echo "=== Inicio OrangeFox fox_16.0 (gts9p decrypt): $(date) ==="

[ -f "$FOX_DIR/build/envsetup.sh" ] || { echo "Falta fox_16.0 sincronizado"; exit 1; }

# Árbol de dispositivo copiado con rsync (el build no sigue symlinks; rsync conserva los blobs ignorados por git)
mkdir -p "$FOX_DIR/device/samsung"
[ -L "$FOX_DIR/device/samsung/gts9p" ] && rm -f "$FOX_DIR/device/samsung/gts9p"
rsync -a --delete --exclude=.git "$DEVICE_SRC/" "$FOX_DIR/device/samsung/gts9p/"

# Parches propios sobre fox_16.0 (guardados en el device tree para sobrevivir a repo sync).
# Se aplican solo si no están ya aplicados.
for dir in "$DEVICE_SRC"/patches/*/; do
  proj="$(basename "$dir" | tr '_' '/')"          # system_vold -> system/vold
  for p in "$dir"*.patch; do
    [ -e "$p" ] || continue
    if git -C "$FOX_DIR/$proj" apply -R --check "$p" 2>/dev/null; then
      echo "parche ya aplicado: $proj/$(basename "$p")"
    else
      git -C "$FOX_DIR/$proj" apply "$p" && echo "parche aplicado: $proj/$(basename "$p")"
    fi
  done
done

# Idiomas: solo inglés (en.xml) en la fuente; el español va en el overlay del device tree
# (recovery/root/twres/languages/es-ES.xml). Ahorra ~2 MB sin comprimir.
LANG_SRC="$FOX_DIR/bootable/recovery/gui/theme/common/languages"
LANG_STASH="$BASE/fox16-idiomas-quitados"
mkdir -p "$LANG_STASH"
for f in "$LANG_SRC"/*.xml; do
  [ "$(basename "$f")" = "en.xml" ] || mv -f "$f" "$LANG_STASH/"
done
# Quitar también las copias viejas que quedaron en out/ (make no borra archivos sobrantes)
OUT_LANG="$FOX_DIR/out/target/product/gts9p/recovery/root/twres/languages"
if [ -d "$OUT_LANG" ]; then
  find "$OUT_LANG" -name '*.xml' ! -name en.xml ! -name es-ES.xml -delete
fi
# Restos de módulos quitados en BoardConfig (NTFS, nano): make tampoco los borra de out/
OUT_ROOT="$FOX_DIR/out/target/product/gts9p/recovery/root"
if [ -d "$OUT_ROOT" ]; then
  rm -rf "$OUT_ROOT"/system/bin/{mount,fsck,mkfs}.ntfs "$OUT_ROOT"/system/lib64/libntfs-3g.so \
         "$OUT_ROOT"/system/bin/nano "$OUT_ROOT"/system/bin/nano_twrp-timestamp \
         "$OUT_ROOT"/sbin/nano "$OUT_ROOT"/system/etc/nano
fi

cd "$FOX_DIR"
export ALLOW_MISSING_DEPENDENCIES=true
export FOX_BUILD_DEVICE="gts9p"
export LC_ALL="C"
export USE_CCACHE=1
export CCACHE_DIR="$BASE/../ccache"

set +eu
source build/envsetup.sh
lunch twrp_gts9p-bp2a-eng
rc=$?
set -eu
[ "$rc" -eq 0 ] || { echo "lunch falló ($rc)"; exit 1; }

mka -j16 adbd recoveryimage

PROD="$FOX_DIR/out/target/product/gts9p"

# Comprobaciones antes de copiar nada: librerías y símbolos del descifrado, y tamaño.
"$DEVICE_SRC/tools/extract-decrypt-blobs.sh" check-out "$PROD"
IMG_SIZE="$(python3 "$FOX_DIR/external/avb/avbtool.py" info_image --image "$PROD/recovery.img" | sed -n 's/^Original image size: *\([0-9]*\).*/\1/p')"
LIMIT=109506560
echo "Tamaño de recovery.img: $IMG_SIZE de $LIMIT (libres: $((LIMIT - IMG_SIZE)) B)"
mkdir -p "$OUTD"
cp -f "$PROD/recovery.img" "$OUTD/$NAME.img"
ZIP="$(ls -t "$PROD"/OrangeFox-*.zip 2>/dev/null | head -1 || true)"
[ -n "$ZIP" ] && cp -f "$ZIP" "$OUTD/$NAME.zip"

cd "$OUTD"
cp -f "$NAME.img" recovery.img
tar -H ustar -c recovery.img > "$NAME-odin.tar"
rm -f recovery.img
# Sumas por build (un SHA256SUMS común se sobrescribía en cada compilación)
FILES=("$NAME.img" "$NAME-odin.tar"); [ -f "$NAME.zip" ] && FILES+=("$NAME.zip")
sha256sum "${FILES[@]}" > "$NAME.SHA256SUMS"
cat "$NAME.SHA256SUMS"
echo "=== COMPLETADO: $(date) ==="
ls -l "$OUTD"
