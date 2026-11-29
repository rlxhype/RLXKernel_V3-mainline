#!/usr/bin/env bash
# RLXKernel_V3 / Galaxy A10 — "5.10 görünümü" spoof (DOĞRU ÜSUL)
#
#   uname -r  =>  5.10.0-RLXKernel_V3-mainline
#
# ⚠️  VERSION / PATCHLEVEL / SUBLEVEL DƏYİŞMİRİK!
#     Əgər dəyişsək LINUX_VERSION_CODE 5.10 olur və 4.4 source-da:
#       - fs/sdfat/sdfat.c  -> <linux/iversion.h> (yoxdur) => BUILD FAIL
#       - KernelSU manual hookları 5.10 imzaları ilə compile olur => MOUNT FAIL
#
# Biz yalnız "include/config/kernel.release" / "UTS_RELEASE" string-ini override edirik.
# AOSP libvintf: release "-mainline" ilə bitirsə bütün <kernel> tələbləri SKIP (RuntimeInfo.cpp:101-106).
# Vendor .ko vermagic yoxlaması da atlanır ki, 4.4 modulları 5.10 görünümü ilə yüklənsin.
#
set -euo pipefail

DEFCONFIG="${DEFCONFIG:-a10.config}"              # exynos7885_defconfig + a10.config fragmenti
RELEASE="${RELEASE:-5.10.0-RLXKernel_V3-mainline}"
MODULE_SPOOF="${MODULE_SPOOF:-1}"

MAKEFILE="Makefile"
CFG="arch/arm64/configs/${DEFCONFIG}"

[[ -f "$MAKEFILE" ]] || { echo "Makefile tapılmadı" >&2; exit 1; }
[[ -f "$CFG" ]] || {
    echo "DEFCONFIG tapılmadı: $CFG" >&2
    echo "DEFCONFIG=... mühit dəyişənini düzgün qoy." >&2
    exit 1
}

# ---------- 1. YALNIZ release string override (LINUX_VERSION_CODE qorunur) ----------
# Köhnə override varsa təmizlə (idempotent).
sed -i '/^# RLX_SPOOF_RELEASE_BEGIN$/,/^# RLX_SPOOF_RELEASE_END$/d' "$MAKEFILE"
cat >> "$MAKEFILE" <<EOF
# RLX_SPOOF_RELEASE_BEGIN
define filechk_kernel.release
    echo "${RELEASE}"
endef
# RLX_SPOOF_RELEASE_END
EOF

# Generated faylları sil ki, yeni release string mütləq yazılsın.
rm -f include/config/kernel.release include/generated/utsrelease.h

# ---------- 2. localversion* faylları boşalt (-EurekaV3 / -cip110 əlavə olunmasın) ----------
: > localversion
: > localversion-cip

# ---------- 3. defconfig: CONFIG_LOCALVERSION təmiz, git '+' yox ----------
sed -i '/^CONFIG_LOCALVERSION=/d' "$CFG"
sed -i '/^CONFIG_LOCALVERSION_AUTO=/d' "$CFG"
cat >> "$CFG" <<'EOF'
CONFIG_LOCALVERSION=""
# CONFIG_LOCALVERSION_AUTO is not set
EOF

# ---------- 4. vendor modullarının vermagic yoxlamasını atla ----------
if [[ "$MODULE_SPOOF" == "1" ]]; then
    patched=0
    for f in kernel/module/main.c kernel/module.c; do
        [[ -f "$f" ]] || continue
        if grep -q 'same_magic(modmagic, vermagic' "$f"; then
            sed -i -E 's|!same_magic\(modmagic, vermagic, [^)]*\)|0 /* RLX spoof: vermagic atlanır */|' "$f"
            echo "  vermagic bypass qoyuldu: $f"
            patched=1
            break
        fi
    done
    [[ "$patched" == "1" ]] || echo "  UYARI: same_magic tapılmadı — vermagic yaması qoyulmadı" >&2
else
    echo "  MODULE_SPOOF=0 — vermagic yoxlaması AKTİV"
fi

echo "===== spoof hazır ====="
grep -A3 '# RLX_SPOOF_RELEASE_BEGIN' "$MAKEFILE"
echo "uname -r gözlənilən: ${RELEASE}"
echo "LINUX_VERSION_CODE: dəyişmədi (VERSION/PATCHLEVEL/SUBLEVEL toxunulmadı)"
