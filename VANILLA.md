# VANILLA build — Samsung Galaxy A05m (SM-A055F) camera/torch test

Phase-1 **clean vanilla** kernel build for the A05m (MT6768, kernel 4.19
non-GKI), to test whether this tree gives **working camera + flashlight**
on G85-JDM / rsuntk-derived trees where vanilla builds are said to break
(`camerahalserver` SIGSEGV loop, “Can't turn on flashlight because the
light is being used by another app”).

## What “vanilla” means here

* **No root of any kind**: no KernelSU / KernelSU-Next / SukiSU, no SUSFS,
  no SELinux-hide / KPM / extra root hooks.
* Config = `arch/arm64/configs/rsuntk-a05m_defconfig` (content-identical to
  `arch/arm64/configs/stock/a05m-stock_defconfig`) + `arch/arm64/configs/vanilla.config`
  (only sets `CONFIG_LOCALVERSION`).
* The `rsuntk.config` fragment is **deliberately not merged** — that is the
  fragment that enables `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`,
  `CONFIG_KSU_CMDLINE=y`.
* Camera / flashlight / MTK cam / imgsensor / LED drivers are untouched:
  `CONFIG_MTK_S96818_CAMERA=y`, `CONFIG_MTK_IMGSENSOR=y`,
  `CONFIG_MTK_FLASHLIGHT=y` (OCP8111), `CONFIG_LEDS_CLASS=y`.
* Wi-Fi: `CONFIG_MTK_COMBO=y` (CONSYS_6768) with `CONFIG_MTK_COMBO_WIFI=y` —
  the same as stock. BT: note that **both `CONFIG_BT` and
  `CONFIG_MTK_COMBO_BT` are disabled in this defconfig** (identical to
  `a05m-stock_defconfig`) — any BT behaviour you see is stock config
  behaviour, unchanged by the vanilla build.

## Toolchain

Matches the compiler that generated the defconfig header:

* **Android clang 11.0.1 (build 6443078, based on r383902)** + integrated
  assembler (`LLVM=1 LLVM_IAS=1`), `CROSS_COMPILE=aarch64-linux-gnu-`
  (kbuild convention; all tools resolve to LLVM when `LLVM=1`).
* GitHub mirror used by CI and local builds:
  <https://github.com/crdroidandroid/android_prebuilts_clang_host_linux-x86_clang-6443078>
  (identical AOSP prebuilt; the original single-tarball source is
  `https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/android-11.0.0_r28/clang-r383902.tar.gz`).
* Host tools: `make`, `bison`, `flex`, `bc`, `libssl-dev`
  (Ubuntu: `apt-get install build-essential bison flex bc libssl-dev zip`).

## Build

```sh
export PATH=/path/to/clang-r383902/bin:$PATH
bash build_vanilla.sh
# outputs: out/arch/arm64/boot/Image, out/build-info.txt, out/dist/
```

Or manually:

```sh
make O=out ARCH=arm64 LLVM=1 LLVM_IAS=1 CLANG_TRIPLE=aarch64-linux-gnu- \
     rsuntk-a05m_defconfig vanilla.config
make O=out ARCH=arm64 LLVM=1 LLVM_IAS=1 CLANG_TRIPLE=aarch64-linux-gnu- -j$(nproc) Image
```

## CI

`.github/workflows/vanilla-kernel.yml` builds on every push (and on manual
`workflow_dispatch`) and uploads the artifact
**`samsung-a05m-Miez12208-VANILLA-cam-test`** containing:

* `Image` — the kernel image
* `samsung-a05m-Miez12208-VANILLA-cam-test-Image-only.zip` — Image (+build-info) only
* `build-info.txt` — defconfig, commit, toolchain, and the verified
  “no CONFIG_KSU*” root check
* `System.map`, `resolved.config`

## Flash notes (A05m)

Same procedure as a typical A05m AnyKernel/Image flash — replace only the
kernel `Image` in the boot image:

1. Boot device into fastboot/bootloader or use a root-capable recovery/adb
   with the usual A05m tooling (e.g. `magiskboot`, TWRP-style dd, or
   AnyKernel3 zip).
2. Unpack your current working `boot.img`, replace `kernel` with this
   build's `Image`, repack, and flash `boot` (AnyKernel3:
   drop `Image` into an rsuntk/AnyKernel3 zip with
   `BLOCK=/dev/block/by-name/boot`, or flash the repacked boot.img via
   `fastboot flash boot` / `dd` from recovery).
3. Do **not** flash vendor/dtbo — this phase only replaces the kernel.
4. If the device previously ran a KernelSU build: clear the KSU manager app
   data or dirty-flash; the vanilla kernel simply has no root.

After flashing, verify:

* device boots;
* camera app opens and takes a photo (watch `logcat` for `camerahalserver`);
* flashlight toggles from Quick Settings without
  “Can't turn on flashlight because the light is being used by another app”;
* note Wi-Fi / BT state if easy.

`uname -r` should read `4.19.325-st5-Miez12208-VANILLA-cam-test`
(`-st5` comes from the tree's `localversion-st`).
