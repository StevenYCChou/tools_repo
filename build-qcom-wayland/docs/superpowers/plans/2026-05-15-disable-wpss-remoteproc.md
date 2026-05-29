# Disable WPSS Remoteproc Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate the repeated `qcom_q6v5_pas: fatal error without message` crash/recovery loop by disabling the WPSS (Wireless Processor SubSystem) in the device tree, without touching Qualcomm's vendor layers.

**Architecture:** The active kernel is `linux-qcom-custom` (`PREFERRED_PROVIDER_virtual/kernel = "linux-qcom-custom"` in `meta-qcom-hwe/conf/machine/include/qcom-base.inc`). In this recipe the WPSS is enabled directly in the upstream Qualcomm kernel source (`qcs6490-rb3gen2.dts`, line 923-926) — not via a patch. We create a thin `meta-local` Yocto layer that appends a single new DTS patch to `linux-qcom-custom`. The patch adds a second `&remoteproc_wpss` stanza that sets `status = "disabled"`, which overrides the existing `"okay"` (DTC keeps the last value). The Qualcomm layer is never modified; `meta-local` is the only thing committed.

**Tech Stack:** Yocto (Scarthgap), `linux-qcom-custom` 6.6 recipe, ARM64 Device Tree, `meta-local` BSP layer.

---

### Yocto concepts you need for this plan

Before touching files, skim these three ideas:

1. **Layer** — a directory of recipes that Yocto processes alongside vendor layers. You isolate your changes here so `repo sync` never clobbers them.
2. **`.bbappend`** — a file in your layer that *extends* an existing recipe (here, `linux-qcom-custom_6.6.bb`) without copying or editing the original. It can append extra patch files to `SRC_URI`.
3. **DTS node override** — in ARM Device Tree source, referencing the same node twice is legal. The compiler merges the stanzas; the **last** value for each property wins. So a second `&remoteproc_wpss { status = "disabled"; }` defeats the `"okay"` set in the vendor source.

---

### Task 1: Create the meta-local layer skeleton

**Files to create:**
- `layers/meta-local/conf/layer.conf`
- `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend`
- `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0001-qcs6490-rb3gen2-disable-wpss.patch`

- [ ] **Step 1: Create directories**

  ```bash
  mkdir -p /home/ycchou/bin/repo_tool/layers/meta-local/conf
  mkdir -p /home/ycchou/bin/repo_tool/layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6
  ```

- [ ] **Step 2: Write `conf/layer.conf`**

  Create `/home/ycchou/bin/repo_tool/layers/meta-local/conf/layer.conf` with this exact content:

  ```bitbake
  BBPATH .= ":${LAYERDIR}"
  BBFILES += "${LAYERDIR}/recipes-*/*/*.bb \
              ${LAYERDIR}/recipes-*/*/*.bbappend"
  BBFILE_COLLECTIONS += "meta-local"
  BBFILE_PATTERN_meta-local = "^${LAYERDIR}/"
  BBFILE_PRIORITY_meta-local = "10"
  LAYERVERSION_meta-local = "1"
  LAYERDEPENDS_meta-local = "core"
  LAYERSERIES_COMPAT_meta-local = "scarthgap"
  ```

  `BBFILE_PRIORITY_meta-local = "10"` must be higher than `meta-qcom-hwe` (typically 6–8) so your `.bbappend` takes effect.

- [ ] **Step 3: Write the `.bbappend`**

  Create `/home/ycchou/bin/repo_tool/layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend` with this exact content:

  ```bitbake
  FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

  SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch"
  ```

  `${BPN}` expands to `linux-qcom-custom`, `${PV}` to `6.6`, so Yocto looks for patch files under `linux-qcom-custom-6.6/` — the directory you just created.

- [ ] **Step 4: Write the DTS patch**

  Create `/home/ycchou/bin/repo_tool/layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0001-qcs6490-rb3gen2-disable-wpss.patch` with this exact content (tabs, not spaces, inside the DTS stanza):

  ```
  From: Yen-Cheng Chou <yen@midoriwise.com>
  Date: Thu, 15 May 2026 00:00:00 +0000
  Subject: [PATCH] arm64: dts: qcom: qcs6490-rb3gen2: Disable WPSS remoteproc

  WiFi is not required for this build. The WPSS firmware is absent,
  causing qcom_q6v5_pas to crash and restart every ~10 s.  Override the
  vendor status with "disabled" so qcom_q6v5_pas never probes the node.
  ---
   arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts | 5 +++++
   1 file changed, 5 insertions(+)

  diff --git a/arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts b/arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts
  --- a/arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts
  +++ b/arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts
  @@ -923,6 +923,11 @@
   &remoteproc_wpss {
   	firmware-name = "qcom/qcs6490/wpss.mbn";
   	status = "okay";
   };
   
  +&remoteproc_wpss {
  +	status = "disabled";
  +};
  +
   &spi3 {
  ```

  > **Indentation note:** The lines inside the DTS blocks use a **tab character** (not spaces). Make sure your editor does not convert tabs to spaces when you save the patch file.

- [ ] **Step 5: Initialise git in meta-local and commit**

  ```bash
  cd /home/ycchou/bin/repo_tool/layers/meta-local
  git init
  git add conf/layer.conf \
          recipes-kernel/linux/linux-qcom-custom_6.6.bbappend \
          recipes-kernel/linux/linux-qcom-custom-6.6/0001-qcs6490-rb3gen2-disable-wpss.patch
  git commit -m "meta-local: initial layer with WPSS disable patch"
  ```

---

### Task 2: Register meta-local in the build

**Files to modify:**
- `build-qcom-wayland/conf/bblayers.conf`

- [ ] **Step 1: Add meta-local to `bblayers.conf`**

  Open `build-qcom-wayland/conf/bblayers.conf`. Find the line:

  ```
  EXTRALAYERS ?= " \
  "
  ```

  Change it to:

  ```
  EXTRALAYERS ?= " \
    ${WORKSPACE}/layers/meta-local \
  "
  ```

  > **Note:** `bblayers.conf` is re-generated each time you run `source setup-environment`. To make this permanent, export `EXTRALAYERS` before sourcing:
  > ```bash
  > export EXTRALAYERS=/home/ycchou/bin/repo_tool/layers/meta-local
  > MACHINE=qcs6490-rb3gen2-vision-kit DISTRO=qcom-wayland source setup-environment
  > ```
  > For now, editing the file directly is fine for a single build session.

- [ ] **Step 2: Verify Yocto can see the new layer**

  From inside the build directory (or after sourcing the environment):

  ```bash
  cd /home/ycchou/bin/repo_tool/build-qcom-wayland
  bitbake-layers show-layers 2>/dev/null | grep meta-local
  ```

  Expected output:
  ```
  meta-local         /home/ycchou/bin/repo_tool/layers/meta-local  10
  ```

  If nothing appears, check that the path in `bblayers.conf` is correct and that `conf/layer.conf` exists.

---

### Task 3: Build the kernel with the new patch

**Files:** No changes — build step only.

- [ ] **Step 1: Enter the Yocto build environment**

  ```bash
  cd /home/ycchou/bin/repo_tool
  MACHINE=qcs6490-rb3gen2-vision-kit DISTRO=qcom-wayland source setup-environment
  ```

  If you exported `EXTRALAYERS` as shown in Task 2, include that export before sourcing.

- [ ] **Step 2: Clean and rebuild only the kernel**

  ```bash
  bitbake linux-qcom-custom -c cleansstate && bitbake linux-qcom-custom
  ```

  Yocto discards the previously patched source, re-patches (including your new patch), and recompiles the kernel and all DTBs.

  **If the patch fails to apply** (you will see `ERROR: Patch ... does not apply`), it means the line numbers in the patch do not match the actual source. Fix it by regenerating the patch from the live source:

  ```bash
  # 1. Apply only upstream patches (no your patch yet)
  bitbake linux-qcom-custom -c patch

  # 2. Go to the patched source tree
  cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work/qcs6490_rb3gen2_vision_kit-qcom-linux/linux-qcom-custom/6.6/kernel

  # 3. Add the disable stanza at the right place
  #    Find the line after '};' of the remoteproc_wpss block
  grep -n "remoteproc_wpss" arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts

  # 4. Insert after the closing '};' of the wpss block (use your editor)
  #    Add:
  #      &remoteproc_wpss {
  #      <TAB>status = "disabled";
  #      };

  # 5. Generate the patch
  git diff arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts \
    > /home/ycchou/bin/repo_tool/layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0001-qcs6490-rb3gen2-disable-wpss.patch

  # 6. Add the From/Date/Subject header at the top of the generated patch file
  #    (git diff does not include it; 'git format-patch' does, but requires a commit)
  ```

  Then retry `bitbake linux-qcom-custom -c cleansstate && bitbake linux-qcom-custom`.

- [ ] **Step 3: Confirm the patch applied in the built DTS**

  ```bash
  grep -A3 "remoteproc_wpss" \
    /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work/qcs6490_rb3gen2_vision_kit-qcom-linux/linux-qcom-custom/6.6/kernel/arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts \
    | tail -5
  ```

  Expected: the last occurrence ends with `status = "disabled";` — confirming our stanza won.

- [ ] **Step 4: Build the full image**

  ```bash
  bitbake qcom-multimedia-image
  ```

  Expected: `NOTE: Tasks Summary: Attempted NNN tasks of which NNN didn't need to be rerun and 0 failed.`

---

### Task 4: Flash and verify on device

**Files:** No changes — flash/verification step only.

- [ ] **Step 1: Flash the image**

  Put the device into EDL mode (hold EDL button on power-on, or `adb reboot edl`):

  ```bash
  cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit
  ~/bin/QDL_2.5_Linux_x64/qdl --storage ufs \
    prog_firehose_ddr.elf \
    rawprogram0.xml rawprogram1.xml rawprogram2.xml rawprogram3.xml rawprogram4.xml rawprogram5.xml \
    patch0.xml patch1.xml patch2.xml patch3.xml patch4.xml patch5.xml
  ```

  Device reboots automatically when flashing completes.

- [ ] **Step 2: Capture the boot log**

  ```bash
  fuser -k /dev/ttyUSB0 2>/dev/null   # release any stale process
  UART_LOG=/tmp/uart-verify-$(date +%s).log
  sg dialout -c "stty -F /dev/ttyUSB0 115200 raw -echo"
  sg dialout -c "cat /dev/ttyUSB0" >> "$UART_LOG" &
  echo "Capturing to $UART_LOG — power-cycle the device now, then wait 90 s"
  sleep 90
  kill %1
  ```

- [ ] **Step 3: Check for WPSS crash messages**

  ```bash
  grep -i "wpss\|8a00000\|remoteproc.*fatal\|handling crash\|ath11k.*qmi\|failed to download BDF" \
    "$UART_LOG"
  ```

  Expected: **no output**. Any matching line means the patch did not take effect — go back to Task 3 Step 3.

- [ ] **Step 4: Confirm other remoteprocs are still up**

  ```bash
  # Log in and run dmesg
  sg dialout -c "printf 'root\noelinux123\ndmesg | grep -E \"(adsp|cdsp|mpss).*now up\"\n' > /dev/ttyUSB0"
  sleep 4
  strings "$UART_LOG" | grep -i "now up" | tail -10
  ```

  Expected: lines containing `adsp` and `cdsp` with `"is now up"`. MPSS may or may not be present depending on firmware availability, but ADSP and CDSP must not have regressed.
