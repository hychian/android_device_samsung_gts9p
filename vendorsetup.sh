# Variables de entorno de OrangeFox: su script (vendor/recovery/OrangeFox_A16.sh) solo
# las ve si se exportan antes de `lunch` (envsetup las guarda en /tmp/gts9p/fox_env.sh).
# Las de BoardConfig.mk no le llegan.

# Sin AromaFM (gestor de archivos antiguo en sdcard/Fox/FoxFiles del zip; OrangeFox ya trae el suyo)
export FOX_DELETE_AROMAFM=1
