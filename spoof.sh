#!/usr/bin/env bash
# RLXKernel_V3 / Galaxy A10 — "5.10 görünümü" spoof
#
#   uname -r  =>  5.10.0-RLXKernel_V3-mainline
#
# AOSP libvintf məntiqi:
#   RuntimeInfo-target.cpp:100  uname release "-mainline" ilə bitərsə mIsMainline = true
#   RuntimeInfo.cpp:101-106     mainline kernel üçün BÜTÜN <kernel> tələbləri SKIP edilir
# => 5.10 görünümü + "-mainline" = VINTF kernel/config yoxlamasından tam bypass.
#
# Əlavə olaraq vendor .ko modullarının vermagic yoxlaması atlanır (MODULE_SPOOF=1).
# Atlanmasa: "Invalid module format: vermagic mismatch" => WiFi/kamera/dtb modulları yüklənməz.
#
# Normal kernelə qayıtmaq üçün spoof addımını workflow-dan sil / bu skripti işlətmə.
# Source hər build-da təzədən checkout olunur — yamaqlar işçi qovluğunda qalır.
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

# ---------- 1. uname versiyasını 5.10 et ----------
major="${RELEASE%%.*}"
rest="${RELEASE#*.}"
minor="${rest%%.*}"
rest="${rest#*.}"
sub="${rest%%-*}"
extra="-${rest#*-}"

sed -i -E \
    -e "s/^VERSION[[:space:]]*=.*/VERSION = ${major}/" \
    -e "s/^PATCHLEVEL[[:space:]]*=.*/PATCHLEVEL = ${minor}/" \
    -e "s/^SUBLEVEL[[:space:]]*=.*/SUBLEVEL = ${sub}/" \
    -e "s/^EXTRAVERSION[[:space:]]*=.*/EXTRAVERSION = ${extra}/" \
    "$MAKEFILE"

grep -q '^EXTRAVERSION' "$MAKEFILE" || echo "EXTRAVERSION = ${extra}" >> "$MAKEFILE"

# ---------- 2. localversion* və defconfig: heç bir əlavə suffix qalmasın ----------
# android-15 branch-ındakı localversion = -EurekaV3, localversion-cip = -cip110
: > localversion
: > localversion-cip

sed -i '/^CONFIG_LOCALVERSION=/d' "$CFG"
sed -i '/^CONFIG_LOCALVERSION_AUTO=/d' "$CFG"
cat >> "$CFG" <<'EOF'
CONFIG_LOCALVERSION=""
# CONFIG_LOCALVERSION_AUTO is not set
EOF

# ---------- 3. vendor modullarının vermagic yoxlamasını atla ----------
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
    echo "  MODULE_SPOOF=0 — vermagic yoxlaması AKTİV (modullar uyuşmayacaq)"
fi

echo "===== spoof hazır ====="
grep -E '^(VERSION|PATCHLEVEL|SUBLEVEL|EXTRAVERSION)[[:space:]]*=' "$MAKEFILE"
echo "Gözlənilən uname -r: ${RELEASE}"
