#!/usr/bin/env bash
#
# build_vanilla.sh - CLEAN VANILLA kernel build for Samsung Galaxy A05m
# (SM-A055F / MT6768 / kernel 4.19 non-GKI) - camera + flashlight test image.
#
# VANILLA = stock-derived config only:
#   - NO KernelSU / KernelSU-Next / SukiSU
#   - NO SUSFS
#   - NO SELinux-hide / KPM / extra root hooks
# The rsuntk.config fragment (which enables CONFIG_KSU*) is deliberately NOT
# merged. Camera / flashlight / MTK cam / imgsensor / LED drivers are kept
# exactly as the stock-derived defconfig has them.
#
# Toolchain (matches the compiler that generated the defconfig header):
#   Android clang 11.0.1 (build 6443078, based on r383902) with LLVM IAS,
#   CROSS_COMPILE=aarch64-linux-gnu- (never invoked with LLVM=1; kbuild
#   convention only). See VANILLA.md for where to get it.
#
# Host tools required: make, bison, flex, bc, and libssl-dev (for the
# scripts/extract-cert host tool used by CONFIG_SYSTEM_TRUSTED_KEYRING).
#
# Usage:
#   bash build_vanilla.sh            # builds Image into ./out
#   OUT=/path/to/out JOBS=8 bash build_vanilla.sh
#
set -eu

cd "$(dirname "$0")"

ARCH=arm64
DEFCONFIG=${DEFCONFIG:-rsuntk-a05m_defconfig}
FRAGMENT=${FRAGMENT:-vanilla.config}
OUT=${OUT:-$(pwd)/out}
JOBS=${JOBS:-$(nproc)}
ARTIFACT=${ARTIFACT:-samsung-a05m-Miez12208-VANILLA-cam-test}

export ARCH
export LLVM=${LLVM:-1}
export LLVM_IAS=${LLVM_IAS:-1}
export CROSS_COMPILE=${CROSS_COMPILE:-aarch64-linux-gnu-}
export CLANG_TRIPLE=${CLANG_TRIPLE:-aarch64-linux-gnu-}
export KCFLAGS=${KCFLAGS:--w}
export KBUILD_BUILD_USER=${KBUILD_BUILD_USER:-Miez12208}
export KBUILD_BUILD_HOST=${KBUILD_BUILD_HOST:-vanilla-cam-test}

MAKE_ARGS=(ARCH="$ARCH" LLVM="$LLVM" LLVM_IAS="$LLVM_IAS")
[ -n "${LTO:-}" ] && [ "$LTO" != "none" ] && MAKE_ARGS+=(LTO="$LTO")

echo "==> [1/4] Configuring: $DEFCONFIG + $FRAGMENT (VANILLA, zero root)"
make O="$OUT" "${MAKE_ARGS[@]}" "$DEFCONFIG" "$FRAGMENT"

echo "==> [2/4] Verifying: no root-related config symbols"
if grep -E '^CONFIG_(KSU|KERNELSU|SUSFS|KPM)' "$OUT/.config"; then
	echo "ERROR: root-related CONFIG_* found in $OUT/.config" >&2
	echo "       a vanilla build must not contain KernelSU/SUSFS/KPM symbols" >&2
	exit 1
fi

echo "==> [3/4] Building Image (jobs: $JOBS)"
make O="$OUT" "${MAKE_ARGS[@]}" -j"$JOBS" Image

IMAGE="$OUT/arch/arm64/boot/Image"
if [ ! -f "$IMAGE" ]; then
	echo "ERROR: $IMAGE not produced" >&2
	exit 1
fi

echo "==> [4/4] Writing build-info"
GITSHA=$(git rev-parse HEAD 2>/dev/null || echo localbuild)
GITSHORT=$(git rev-parse --short HEAD 2>/dev/null || echo localbuild)
GITBRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo local)
GITDIRTY=no
[ -n "$(git status --porcelain 2>/dev/null)" ] && GITDIRTY=yes
CCVER=$( (clang --version 2>/dev/null || echo 'clang (unknown)') | head -n 1)
IMGSHA=$(sha256sum "$IMAGE" | cut -d' ' -f1)
KVER=$(make O="$OUT" -s kernelrelease 2>/dev/null || echo unknown)

{
	echo "artifact        : $ARTIFACT"
	echo "device          : Samsung Galaxy A05m (SM-A055F / MT6768 / kernel 4.19 non-GKI)"
	echo "purpose         : phase-1 VANILLA cam/torch validation build (zero root)"
	echo "defconfig       : $DEFCONFIG (+ $FRAGMENT fragment)"
	echo "commit          : $GITSHA"
	echo "commit short    : $GITSHORT"
	echo "branch          : $GITBRANCH (dirty: $GITDIRTY)"
	echo "toolchain       : Android clang 11.0.1 (6443078 based on r383902), LLVM=1, LLVM_IAS=1, CROSS_COMPILE=$CROSS_COMPILE"
	echo "compiler string : $CCVER"
	echo "kernelrelease   : $KVER"
	echo "root check      : no CONFIG_KSU* / CONFIG_KERNELSU* / CONFIG_SUSFS* / CONFIG_KPM* symbols (verified)"
	echo "key configs     :"
	grep -E '^CONFIG_(MTK_S96818_CAMERA|MTK_IMGSENSOR|MTK_FLASHLIGHT|MTK_FLASHLIGHT_OCP8111|LEDS_CLASS|MTK_COMBO|MTK_COMBO_WIFI|MTK_COMBO_CHIP_CONSYS_6768|WLAN|BT|MODULES)=' "$OUT/.config" | sed 's/^/  /'
	echo "image           : arch/arm64/boot/Image"
	echo "image sha256    : $IMGSHA"
	echo "build date (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$OUT/build-info.txt"

DIST="$OUT/dist"
rm -rf "$DIST"
mkdir -p "$DIST"
cp "$IMAGE" "$DIST/Image"
cp "$OUT/build-info.txt" "$DIST/"
cp "$OUT/System.map" "$DIST/" 2>/dev/null || true
cp "$OUT/.config" "$DIST/resolved.config"
( cd "$DIST" && zip -q "$ARTIFACT-Image-only.zip" Image build-info.txt )

echo ""
echo "==> Build done."
echo "    Image      : $IMAGE"
echo "    build-info : $OUT/build-info.txt"
echo "    dist       : $DIST"
