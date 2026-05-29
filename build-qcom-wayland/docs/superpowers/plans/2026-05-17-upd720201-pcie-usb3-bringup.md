# uPD720201 PCIe-to-USB3 Bring-Up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bring up the Renesas μPD720201 PCIe-to-USB3 hub on AR6490QC01, delivering working USB3 Type-A HOST1 and HOST2 ports via the `xhci-pci-renesas` kernel driver.

**Architecture:** The uPD720201 is already detected on PCIe1 (`0001:01:00.0`) and GPIO_162 reset is already deasserted. The only blocker is a dangling firmware symlink — `usb.bb` installs `/usr/lib/firmware/renesas_usb_fw.mem → /var/usbfw/renesas_usb_fw.mem` but no `usb_fw` partition exists, so `/var/usbfw/` is always empty. A `usb.bbappend` in `meta-local` replaces the symlink with the real binary. QPS615 DTS noise (Priority 2) is addressed by a new kernel patch and DTSI.

**Tech Stack:** Yocto/BitBake (scarthgap), Linux 6.6, DTS overlays, `xhci-pci-renesas` kernel driver

---

## File Map

| Action | Path |
|--------|------|
| Create | `layers/meta-local/recipes-bsp/usb/usb.bbappend` |
| Create | `layers/meta-local/recipes-bsp/usb/usb/renesas_usb_fw.mem` ← binary (obtained in Task 1) |
| Create | `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0003-ar6490qc01-pcie1-drop-qps615.patch` |
| Modify | `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend` |
| Modify | `layers/meta-local/conf/layer.conf` (if image install changes needed) |

---

## Task 1: Obtain the Renesas USB Firmware Binary

**Files:**
- Create: `layers/meta-local/recipes-bsp/usb/usb/renesas_usb_fw.mem` (binary, from source below)

**Background:** `usb.bb` (meta-qcom-hwe) creates a symlink
`/usr/lib/firmware/renesas_usb_fw.mem → /var/usbfw/renesas_usb_fw.mem`
expecting a dedicated `usb_fw` UFS partition. No such partition exists for this board, so the symlink is always dangling. The fix is to source the real binary and install it over the symlink via a `bbappend`.

The binary (`K2026090.mem` from Qualcomm, renamed `renesas_usb_fw.mem`) is in the Dragonboard 845c firmware package at Linaro. It is hardware-independent — the uPD720201 firmware runs the same on all platforms.

- [ ] **Step 1: Extract the firmware binary from the Dragonboard 845c package**

Run from the build directory:

```bash
cd /tmp
wget https://releases.linaro.org/96boards/dragonboard845c/qualcomm/firmware/RB3_firmware_20190529180356-v4.zip
unzip RB3_firmware_20190529180356-v4.zip '17-USB3-201-202-FW/K2026090.mem'
sha256sum 17-USB3-201-202-FW/K2026090.mem
```

Expected SHA256 (verify it matches the dragonboard845c recipe's known-good blob):
```
# Record the output — you will add it to the bbappend SRC_URI checksum in Task 2
```

- [ ] **Step 2: Place the binary in meta-local**

```bash
mkdir -p /home/ycchou/bin/repo_tool/layers/meta-local/recipes-bsp/usb/usb
cp /tmp/17-USB3-201-202-FW/K2026090.mem \
   /home/ycchou/bin/repo_tool/layers/meta-local/recipes-bsp/usb/usb/renesas_usb_fw.mem
```

- [ ] **Step 3: Verify the file is a non-zero binary**

```bash
ls -lh /home/ycchou/bin/repo_tool/layers/meta-local/recipes-bsp/usb/usb/renesas_usb_fw.mem
file /home/ycchou/bin/repo_tool/layers/meta-local/recipes-bsp/usb/usb/renesas_usb_fw.mem
```

Expected: non-zero size, reported as `data` or similar binary format (not ASCII/text).

---

## Task 2: Create usb.bbappend — Replace Dangling Symlink with Real Firmware

**Files:**
- Create: `layers/meta-local/recipes-bsp/usb/usb.bbappend`

**Background:** The `usb.bb` recipe's `do_install:append:qcm6490()` creates the symlink. Our bbappend runs an additional `:append` after it, removing the symlink and installing the real file. Yocto executes multiple `:append` fragments in include order, so `meta-local` (priority 10) appends after `meta-qcom-hwe`.

- [ ] **Step 1: Write the bbappend**

Create `/home/ycchou/bin/repo_tool/layers/meta-local/recipes-bsp/usb/usb.bbappend` with:

```bitbake
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI:append = " file://renesas_usb_fw.mem"

do_install:append:qcm6490() {
    rm -f ${D}${nonarch_base_libdir}/firmware/renesas_usb_fw.mem
    install -m 0644 ${WORKDIR}/renesas_usb_fw.mem \
        ${D}${nonarch_base_libdir}/firmware/renesas_usb_fw.mem
}
```

- [ ] **Step 2: Build the usb package alone to verify the bbappend is parsed correctly**

```bash
cd /home/ycchou/bin/repo_tool
MACHINE=qcs6490-rb3gen2-vision-kit DISTRO=qcom-wayland EXTRALAYERS=meta-local \
    source setup-environment build-qcom-wayland
bitbake usb -c cleansstate && bitbake usb
```

Expected: task completes without parse errors or QA warnings.

- [ ] **Step 3: Verify the installed file is a real file, not a symlink**

```bash
ls -la tmp-glibc/work/armv8-2a-qcom-linux/usb/1.0/packages-split/usb/usr/lib/firmware/renesas_usb_fw.mem
```

Expected: `-rw-r--r--` (regular file), NOT `lrwxrwxrwx`.

- [ ] **Step 4: Build the full image**

```bash
bitbake qcom-multimedia-image
```

Expected: build completes, image in `tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit/`.

- [ ] **Step 5: Confirm the rootfs has the real file**

```bash
ls -la tmp-glibc/work/qcs6490_rb3gen2_vision_kit-qcom-linux/qcom-multimedia-image/1.0/rootfs/usr/lib/firmware/renesas_usb_fw.mem
```

Expected: regular file, not a symlink.

- [ ] **Step 6: Commit**

```bash
cd /home/ycchou/bin/repo_tool/layers/meta-local
git add recipes-bsp/usb/usb.bbappend recipes-bsp/usb/usb/renesas_usb_fw.mem
git commit -m "meta-local: install real renesas_usb_fw.mem to fix uPD720201 xHCI firmware

usb.bb (meta-qcom-hwe) creates a symlink /usr/lib/firmware/renesas_usb_fw.mem
pointing to /var/usbfw/renesas_usb_fw.mem, expecting a dedicated usb_fw UFS
partition. No such partition exists on AR6490QC01, leaving a dangling symlink
and causing xhci-pci-renesas to fall back to ROM with ETIMEDOUT (-110).

Replace the symlink with the real K2026090.mem binary from the Qualcomm/Renesas
uPD720201 firmware package."
```

---

## Task 3: Flash and Verify USB3 Host Controller (REQ-02 / REQ-05)

**Files:** (none — verification only)

- [ ] **Step 1: Flash the image**

Connect the board in EDL mode (hold VOL_DOWN at power-on), then:

```bash
cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit/qcom-multimedia-image
~/bin/QDL_2.5_Linux_x64/qdl --storage ufs prog_firehose_ddr.elf rawprogram*.xml patch*.xml
```

- [ ] **Step 2: Open UART console and boot the board**

```bash
stty -F /dev/ttyUSB0 115200 raw -echo
cat /dev/ttyUSB0 &
```

Login: `root` / `oelinux123`

- [ ] **Step 3: Verify firmware loads and xHCI probes (REQ-02)**

```bash
dmesg | grep -i "renesas\|xhci\|pcie1\|1912:0014"
```

Expected output (all must appear):
```
xhci_hcd 0001:01:00.0: xHCI Host Controller
xhci_hcd 0001:01:00.0: new USB bus registered, assigned bus number N
usb usb<N>: New USB device found, idVendor=1d6b, idProduct=0003   ← SS root hub
usb usb<M>: New USB device found, idVendor=1d6b, idProduct=0002   ← HS root hub
```

Must NOT appear: `failed to load firmware renesas_usb_fw.mem` or `can't setup: -110`

- [ ] **Step 4: Confirm uPD720201 in lspci (REQ-02)**

```bash
lspci
```

Expected: a line with `Renesas Technology Corp. uPD720201 USB 3.0 Host Controller` (PCI ID `1912:0014`) on bus `0001:01`.

- [ ] **Step 5: Confirm SuperSpeed root hub in lsusb (REQ-02)**

```bash
lsusb -t
```

Expected: a tree entry showing `xHCI Host Controller` with both a SuperSpeed (5000M) and High-Speed (480M) root hub.

- [ ] **Step 6: Plug USB3 flash drive into HOST1, verify enumeration (REQ-05)**

```bash
# After plugging device:
lsusb -t
dmesg | tail -20
ls /dev/sd*
```

Expected:
- Device appears under the uPD720201 xHCI host at SuperSpeed (5000M)
- A `/dev/sdX` block device appears
- No errors in dmesg

- [ ] **Step 7: Repeat for HOST2**

Unplug from HOST1, plug into HOST2 (CN13A), repeat Step 6. Expected: same behaviour.

- [ ] **Step 8: Verify VBUS always-on (REQ-03)**

```bash
# With no USB device plugged:
dmesg | grep -i "vbus\|HOST1\|HOST2"
# Measure 5V at HOST1 and HOST2 VBUS pins with multimeter (4.75–5.25V expected)
```

---

## Task 4: Create QPS615 PCIe1 Suppression DTS Patch (REQ-01 — Priority 2)

**Files:**
- Create: `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0003-ar6490qc01-pcie1-drop-qps615.patch`
- Modify: `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend`

**Background:** `qcs6490-addons-rb3gen2.dtsi` adds QPS615 PCIe switch topology under `&pcie1` (a `pcieport0: pcie@0` child node with QPS615 Ethernet endpoints) and sets `dummy-supply = <&qps615_switch>`. QPS615 is not populated on AR6490QC01, so the kernel emits `I2c write failed ret -110` noise at boot. This is cosmetic — PCIe enumeration and xHCI are not blocked.

The fix adds a new DTSI included from `qcs6490-addons-ar6490qc01.dts` that deletes the QPS615 nodes via `/delete-property/` and `/delete-node/`.

- [ ] **Step 1: Create the DTSI file**

The patch will create `arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi` containing:

```dts
// SPDX-License-Identifier: BSD-3-Clause
/*
 * AR6490QC01 Rev 0.1 — PCIe1 QPS615 topology suppression
 *
 * qcs6490-addons-rb3gen2.dtsi adds a QPS615 PCIe switch topology under pcie1
 * (pcieport0 node + QPS615 Ethernet endpoints) and references qps615_switch
 * via dummy-supply. QPS615 is not populated on AR6490QC01; delete those nodes
 * to eliminate I2C probe noise at boot.
 */

&pcie1 {
	/delete-property/ dummy-supply;
	/delete-node/ pcie@0;
};
```

- [ ] **Step 2: Update `qcs6490-addons-ar6490qc01.dts` to include the new DTSI**

Add `#include "qcs6490-addons-ar6490qc01-usb3hub.dtsi"` after the existing includes.

The resulting top-level DTS includes section becomes:

```dts
#include "qcs6490-rb3gen2.dts"
#include "qcs6490-addons-rb3gen2.dtsi"
#include "qcs6490-addons-ar6490qc01-usb2hub.dtsi"
#include "qcs6490-addons-ar6490qc01-usb3hub.dtsi"
```

- [ ] **Step 3: Create the patch file**

```bash
cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work-shared/qcs6490-rb3gen2-vision-kit/kernel-source
git diff HEAD -- arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts \
               arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi \
    > /home/ycchou/bin/repo_tool/layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0003-ar6490qc01-pcie1-drop-qps615.patch
```

Alternatively, write the patch directly. The expected patch content:

```patch
From: Yen-Cheng Chou <yen@midoriwise.com>
Date: Sun, 17 May 2026 00:00:00 +0000
Subject: [PATCH] arm64: dts: qcom: AR6490QC01: suppress QPS615 PCIe1 topology

QPS615 PCIe switch is not populated on the AR6490QC01 carrier board.
qcs6490-addons-rb3gen2.dtsi adds a pcieport0 child node and dummy-supply
reference to qps615_switch under pcie1. Suppress these to eliminate the
I2C probe error (ret -110) at boot.

Signed-off-by: Yen-Cheng Chou <yen@midoriwise.com>
---
 .../dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi | 17 +++++++++++++++++
 .../boot/dts/qcom/qcs6490-addons-ar6490qc01.dts     |  1 +
 2 files changed, 18 insertions(+)
 create mode 100644 arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi

diff --git a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi
new file mode 100644
index 000000000000..XXXXXXXXXXXXXXXX
--- /dev/null
+++ b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-usb3hub.dtsi
@@ -0,0 +1,17 @@
+// SPDX-License-Identifier: BSD-3-Clause
+/*
+ * AR6490QC01 Rev 0.1 — PCIe1 QPS615 topology suppression
+ *
+ * qcs6490-addons-rb3gen2.dtsi adds a QPS615 PCIe switch topology under pcie1
+ * (pcieport0 node + QPS615 Ethernet endpoints) and references qps615_switch
+ * via dummy-supply. QPS615 is not populated on AR6490QC01; delete those nodes
+ * to eliminate I2C probe noise at boot.
+ */
+
+&pcie1 {
+	/delete-property/ dummy-supply;
+	/delete-node/ pcie@0;
+};
diff --git a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
index XXXXXXXXXXXXXXXX..YYYYYYYYYYYYYYYY 100644
--- a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
+++ b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
@@ -10,6 +10,7 @@
 #include "qcs6490-rb3gen2.dts"
 #include "qcs6490-addons-rb3gen2.dtsi"
 #include "qcs6490-addons-ar6490qc01-usb2hub.dtsi"
+#include "qcs6490-addons-ar6490qc01-usb3hub.dtsi"
```

> **Note on patch hashes:** The `index XXXXXXXX..YYYYYYYY` lines require real git blob hashes from the kernel source tree. Generate the patch using the `git format-patch` or `git diff` approach in Step 3 against the actual kernel tree to get correct hashes. The `0002` patch in this repo was generated the same way.

- [ ] **Step 4: Update `linux-qcom-custom_6.6.bbappend` to apply the new patch**

Current content of `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend`:

```bitbake
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch \
                   file://0002-ar6490qc01-gl852g-usb2-hub-bringup.patch \
                   "
```

Updated content (add the new patch):

```bitbake
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch \
                   file://0002-ar6490qc01-gl852g-usb2-hub-bringup.patch \
                   file://0003-ar6490qc01-pcie1-drop-qps615.patch \
                   "
```

- [ ] **Step 5: Build the kernel to verify the patch applies cleanly**

```bash
bitbake linux-qcom-custom -c cleansstate && bitbake linux-qcom-custom
```

Expected: patch applies, kernel compiles, DTB is generated without errors.

- [ ] **Step 6: Verify the generated DTB has no QPS615 nodes**

```bash
find /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work-shared/qcs6490-rb3gen2-vision-kit/kernel-source \
    -name "qcs6490-addons-ar6490qc01.dtb" | head -1 | \
    xargs dtc -I dtb -O dts | grep -i "qps615\|pcieport\|dummy-supply"
```

Expected: no output (all QPS615 references removed from the AR6490QC01 DTB).

- [ ] **Step 7: Build full image and commit**

```bash
bitbake qcom-multimedia-image
```

Then commit:

```bash
cd /home/ycchou/bin/repo_tool/layers/meta-local
git add recipes-kernel/linux/linux-qcom-custom_6.6.bbappend \
        recipes-kernel/linux/linux-qcom-custom-6.6/0003-ar6490qc01-pcie1-drop-qps615.patch
git commit -m "meta-local: suppress QPS615 PCIe1 topology in AR6490QC01 DTS

QPS615 PCIe Ethernet switch is absent on AR6490QC01. The addons DTSI from
the reference RB3Gen2 adds a pcieport0 child node and I2C-based qps615_switch
dummy-supply reference under pcie1. Without suppression, the kernel emits
I2C write failed ret -110 noise at boot. No functional impact on PCIe1 or
xHCI, but the noise clutters dmesg."
```

---

## Task 5: Flash and Verify QPS615 Cleanup (REQ-01)

**Files:** (none — verification only)

- [ ] **Step 1: Flash the updated image**

```bash
cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit/qcom-multimedia-image
~/bin/QDL_2.5_Linux_x64/qdl --storage ufs prog_firehose_ddr.elf rawprogram*.xml patch*.xml
```

- [ ] **Step 2: Boot and verify no QPS615 errors (REQ-01)**

```bash
dmesg | grep -i qps615
```

Expected: no output.

- [ ] **Step 3: Verify only uPD720201 on PCIe1 (REQ-01)**

```bash
lspci | grep -i "0001:"
```

Expected: only `Renesas Technology Corp. uPD720201 USB 3.0 Host Controller` — no QPS615 switch entries.

- [ ] **Step 4: Re-run USB3 device enumeration smoke test (REQ-05 regression check)**

Plug a USB3 drive into HOST1:

```bash
lsusb -t
dmesg | grep -i "usb\|xhci" | tail -10
```

Expected: device enumerates at SuperSpeed (5000M), no regressions.

---

## Spec Coverage Check

| Requirement | Task | Status |
|-------------|------|--------|
| REQ-01: Suppress QPS615 PCIe1 topology | Task 4, Task 5 | Covered |
| REQ-02: uPD720201 xHCI recognition + firmware | Task 2, Task 3 | Covered |
| REQ-03: VBUS always-on (verification only) | Task 3 Step 8 | Covered |
| REQ-04: GPIO_162 hub reset (already working) | No work needed — confirmed in pre-fix analysis | N/A |
| REQ-05: USB3 device enumeration HOST1/HOST2 | Task 3 Steps 6–7, Task 5 Step 4 | Covered |
