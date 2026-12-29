# PowerVR BXM-4-64 — proprietary (Imagination) userspace driver path

This documents an **alternative** to the open-source Mesa/Zink Vulkan path already
covered in [`debian13-upgrade-guide.md`](debian13-upgrade-guide.md) and
[`porting-guide.md`](porting-guide.md) §4. That path targets the **upstream** kernel
driver (`drivers/gpu/drm/imagination`) on the **mainline** kernel this repo ports
(`7.3.6-sun60i+` / `7.4`). The path below instead targets boards still running the
**vendor** BSP kernel (`6.6.98-vendor-sun60iw2`, `pvrsrvkm.ko`), where Mesa's open driver
cannot work at all — it only speaks the upstream `drm/imagination` kernel protocol, which
the vendor `pvrsrvkm` driver does not implement. Confirmed failure mode on the vendor
kernel:
```
MESA: error: Opening /dev/dri/card1 failed: No such device
GPU0: deviceName = llvmpipe, deviceType = PHYSICAL_DEVICE_TYPE_CPU
```
`card1`/`renderD128` exist as DRM nodes, but the vendor kernel driver refuses the open
protocol the new Mesa expects — not a missing-package issue, a protocol mismatch.

## Files in this repo
- [`scripts/fetch-powervr-proprietary-driver.sh`](../scripts/fetch-powervr-proprietary-driver.sh)
  — downloads `xserver-xorg-img-bxm_1.21.1-2_arm64.deb` from
  `orangepi-xunlong/rk-rootfs-build` (branch `sun60iw2_packages`, path `xserver_trixie/`)
  and verifies its SHA256 (not vendored in this repo — same policy as
  `fetch-firmware.sh` for the PowerVR firmware blob). Requires `pvrsrvkm.ko` already
  loaded with a matching `vermagic` (stock on vendor BSP images — no kernel module
  rebuild needed).
- [`configs/vulkan/powervr_img.icd.json`](../configs/vulkan/powervr_img.icd.json) — Vulkan
  ICD manifest. **The `.deb` does not ship one.** Install at
  `/usr/share/vulkan/icd.d/powervr_img.json`.
- [`scripts/apply-glamor-xorg-powervr.sh`](../scripts/apply-glamor-xorg-powervr.sh) /
  [`scripts/revert-glamor-xorg-powervr.sh`](../scripts/revert-glamor-xorg-powervr.sh) —
  inject/remove `Environment=LD_LIBRARY_PATH=/usr/local/lib:/usr/lib` in whichever systemd
  unit starts your Xorg session (pass its path as `$1`). Required for Xorg's `glamor`
  backend to resolve the PowerVR libs instead of Debian's own generic Mesa
  `libgbm1`/`libgles2` — mixing the two **segfaults**.

## Install
```bash
./scripts/fetch-powervr-proprietary-driver.sh /tmp
dpkg -i /tmp/xserver-xorg-img-bxm_1.21.1-2_arm64.deb   # clean install, no file conflicts

# Vulkan init fails with VK_ERROR_INITIALIZATION_FAILED (code -3, nothing in dmesg)
# until these 9 are installed — found one at a time via `strace -f -e trace=openat`:
apt-get install -y libexpat1 libxcb-dri3-0 libxcb-present0 libxcb-dri2-0 libxcb-sync1 \
  libxcb-xfixes0 libxshmfence1 libxcb-randr0 libxcb-shm0

install -D -m644 configs/vulkan/powervr_img.icd.json /usr/share/vulkan/icd.d/powervr_img.json

# Optional, only if you also want Xorg's own 2D compositing (glamor) GPU-accelerated:
./scripts/apply-glamor-xorg-powervr.sh /etc/systemd/system/<your-xorg-unit>.service
```

## Result (measured, A733 / Orange Pi 4 Pro, vendor kernel `6.6.98-vendor-sun60iw2`)
`vulkaninfo --summary`:
```
deviceName         = PowerVR B-Series BXM-4-64 MC1
driverID           = DRIVER_ID_IMAGINATION_PROPRIETARY
apiVersion         = 1.3.277
driverVersion      = 1.588.1135 (24.2@6603887)
```
`glmark2-es2-drm --winsys-options drm-device=/dev/dri/card0` (direct DRM, no Xorg) —
**`LD_LIBRARY_PATH=/usr/local/lib:/usr/lib` is required even for this direct-DRM path**,
or it segfaults mixing libs:
```
GL_VENDOR:   Imagination Technologies
GL_RENDERER: PowerVR B-Series BXM-4-64
GL_VERSION:  OpenGL ES 3.2
```
19–580 FPS depending on scene (build/texture 400-580, phong 443, jellyfish 132, refract
19-30), SoC 52–61°C sustained under load, no throttling observed.

Xorg `glamor` (via `apply-glamor-xorg-powervr.sh`), confirmed in **production** on a real
board (not just an isolated test bench), including surviving a full power-cycle reboot:
```
(II) modeset(0): glamor X acceleration enabled on PowerVR B-Series BXM-4-64
(II) modeset(0): glamor initialized
```
This accelerates Xorg's own core 2D compositing — every window it draws, including a
plain Xlib/Tk app that never calls any GL API itself — a different code path from
AIGLX/DRI3 client-side GL rendering, covered next.

**Caveat found in production**: `glamor` only negotiates correctly if the system D-Bus is
already healthy *before* Xorg starts. An Xorg process that started while `dbus.service`
was down stays stuck without glamor even after `dbus` is fixed later — it needs Xorg
itself restarted (or the whole system rebooted) after `dbus` is confirmed `active`.

## Known gap: AIGLX/DRI3 client rendering still falls back to `llvmpipe`
```
(EE) AIGLX error: dlopen of /usr/lib/aarch64-linux-gnu/dri/sunxi-drm_dri.so failed
(EE) AIGLX error: unable to load driver sunxi-drm
```
Not a hardware limitation: Mesa 26.1.6's `kmsro` driver table has entries for
`sun4i-drm`/`vc4`/`rockchip`/etc. but is missing `sunxi-drm` (this SoC's kernel driver
name). A symlink alone does not fix it (`undefined symbol: __driDriverExtensions`) — it
needs patching Mesa's `kmsro` table and rebuilding. Not attempted yet.

## Topology constraint anything built on top of this needs to know
`card1` (`pvrsrvkm`, the GPU) has **no display connector** — confirmed via
`/sys/kernel/debug/dri/1/clients`, a split render/display SoC design. Only `card0`
(`sunxi-drm`) can ever scan out to the physical screen. The GPU can only be used for
off-screen rendering (EGL Surfaceless/Device) whose pixels are read back
(`glReadPixels`, or — once DRI3 works — a zero-copy DMA-BUF import) into whatever drives
the display. It can never directly own the screen.

## Risk not ruled out
External reports exist of kernel lockups with this closed driver under GPU-composited
desktops. Not observed here (stress test + real production use so far), but not
confirmed safe under long sustained load either.
