# ES8388 Audio Codec Bring-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bring up the ES8388 I2S audio codec on the AR6490QC01 carrier board: enable the kernel driver, wire the Device Tree, and verify full-duplex playback + capture visible to PipeWire.

**Architecture:** Add a new kernel patch (`0004-ar6490qc01-es8388-audio-codec.patch`) that creates `qcs6490-addons-ar6490qc01-audio.dtsi` and includes it in the existing `qcs6490-addons-ar6490qc01.dts`. The DTSI registers ES8388 on the CODEC_I2C bus, overrides the existing Secondary MI2S stub-codec DAI link with a real ES8388 link, and adds a capture DAI link and active pinctrl states. A `.cfg` kernel config fragment enables `SND_SOC_ES8328_I2C`.

**Tech Stack:** Linux 6.6 kernel (branch `kernel.qclinux.1.0.r1-rel`), Yocto (`meta-local` bbappend pattern), ALSA/ASoC (`sc8280xp.c` machine driver, `es8328-i2c.c` codec driver), `q6apmbedai` LPASS DAI, PipeWire (qcom-wayland distro).

---

## File Map

| File | Action | Purpose |
|---|---|---|
| `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg` | **Create** | Kernel config fragment: enable `SND_SOC_ES8328_I2C` |
| `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch` | **Create** | Kernel patch: new audio DTSI + DTS include |
| `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend` | **Modify** | Register the new patch and cfg fragment |

The patch creates two new files inside the kernel tree:
- `arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi` — ES8388 I2C node, MI2S DAI link overrides, pinctrl active states
- Modifies `arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts` — adds `#include "qcs6490-addons-ar6490qc01-audio.dtsi"`

---

## Background (read before coding)

**What already exists in the kernel tree** (`qcs6490-addons-rb3gen2.dtsi`):
- `mi2s1-playback-dai-link` — `SECONDARY_MI2S_RX` → `msm_stub_codec 2` (stub; we replace this)
- Sleep pinctrl for MI2S1: `mi2s1_data0_sleep` (GPIO_107), `mi2s1_mclk_sleep` (GPIO_105), `mi2s1_sclk_sleep` (GPIO_106), `mi2s1_ws_sleep` (GPIO_108)
- **No** active pinctrl states for MI2S1 (we add them)
- **No** `SECONDARY_MI2S_TX` capture link (we add it)

**GPIO_105 conflict:** GPIO_105 can be either `SEC_MI2S_MCLK` or `MI2S1_DATA1`. The existing RB3Gen2 DTSI labels it as MCLK. **Initial bring-up uses GPIO_105 as MCLK and GPIO_107 (DATA0) for playback only.** Full-duplex requires resolving this — see Task 6.

**Machine driver:** `qcom,qcs6490-rb3gen2-sndcard` compatible is handled by `sound/soc/qcom/sc8280xp.c`. DAI links are entirely DT-driven; the driver handles `SECONDARY_MI2S_RX` / `SECONDARY_MI2S_TX` generically.

**ES8388 driver:** `sound/soc/codecs/es8328-i2c.c` — compatible `"everest,es8388"`, Kconfig symbol `SND_SOC_ES8328_I2C`. The DAI name exposed by this driver is `"es8328-hifi"`.

---

## Task 1: Enable ES8388 Kernel Driver

**Files:**
- Create: `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg`
- Modify: `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend`

- [ ] **Step 1: Create the kernel config fragment**

```
# layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg
CONFIG_SND_SOC_ES8328_I2C=m
```

- [ ] **Step 2: Register the cfg fragment in the bbappend**

Current file (`layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend`):
```
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch \
                   file://0002-ar6490qc01-gl852g-usb2-hub-bringup.patch \
                   file://0003-ar6490qc01-pcie1-drop-qps615.patch \
                   "
```

Add the cfg fragment to `SRC_URI:append` and register it as a config fragment:
```
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch \
                   file://0002-ar6490qc01-gl852g-usb2-hub-bringup.patch \
                   file://0003-ar6490qc01-pcie1-drop-qps615.patch \
                   file://es8388.cfg \
                   "

KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/es8388.cfg"
```

- [ ] **Step 3: Verify the cfg syntax is correct**

```bash
grep "ES8328\|ES8388" layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg
```
Expected: `CONFIG_SND_SOC_ES8328_I2C=m`

- [ ] **Step 4: Commit**

```bash
git add layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg \
        layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend
git commit -m "meta-local: enable ES8328/ES8388 I2C codec kernel driver"
```

---

## Task 2: Identify CODEC_I2C Bus at Runtime

**Files:** None (investigation step — run on the target board)

The schematic routes `I2C_SDA_CODEC` / `I2C_SCL_CODEC` to the ES8388, but the exact QUP SE and Linux i2c bus number are not yet confirmed in the wiki. Do this before writing the DTS node.

- [ ] **Step 1: Boot the current image and list all I2C buses**

```bash
i2cdetect -l
```
Expected output (example):
```
i2c-0   i2c     ...     I2C adapter
i2c-1   i2c     ...     I2C adapter
i2c-2   i2c     ...     I2C adapter
```

- [ ] **Step 2: Probe each bus for a device at 0x10 or 0x11 (ES8388 I2C address)**

ES8388 I2C address: 0x10 when ADDR pin = GND, 0x11 when ADDR pin = VDD. Try both:

```bash
for bus in $(seq 0 9); do
  result=$(i2cdetect -y -r "$bus" 2>/dev/null | grep -E "10|11")
  [ -n "$result" ] && echo "Bus $bus: $result"
done
```

- [ ] **Step 3: Confirm the candidate bus and address**

Once a device is found at 0x10 or 0x11, confirm it responds to a register read:
```bash
i2cdump -y <bus> <addr>
```
ES8388 register 0x00 (CHIP CONTROL 1) should return a non-0x00, non-0xFF value on a live device.

- [ ] **Step 4: Record the findings**

Note the bus number (e.g., `i2c-3`) and I2C address (0x10 or 0x11). These values go directly into the DTS in Task 3.

Update the wiki page at:
`docs/ar6490-wiki/wiki/topics/ar6490qc01-schematic-ic-wiring.md`
under the ES8388 section — add the confirmed I2C bus number and address.

---

## Task 3: Write the Audio DTSI (Playback Path)

**Files:**
- Create: `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch`

This task wires up playback only first (GPIO_105 = MCLK, GPIO_107 = DATA0). Capture is added in Task 5.

The patch creates `qcs6490-addons-ar6490qc01-audio.dtsi` in the kernel tree and modifies `qcs6490-addons-ar6490qc01.dts` to include it.

- [ ] **Step 1: Write the patch file**

Replace `<I2C_BUS>` with the bus alias from Task 2 (e.g., `i2c3`) and `<ES8388_ADDR>` with the address (e.g., `0x10`).

```
From: Yen-Cheng Chou <yen@midoriwise.com>
Date: Thu, 29 May 2026 00:00:00 +0000
Subject: [PATCH] arm64: dts: qcom: AR6490QC01: add ES8388 audio codec

Add qcs6490-addons-ar6490qc01-audio.dtsi to bring up the ES8388
I2S audio codec on the Midoriwise AR6490QC01 Rev 0.1 carrier board.

The ES8388 (U26) is connected via:
  - Secondary MI2S (MI2S_1): GPIO_106=SCK, GPIO_107=DATA0, GPIO_108=WS,
    GPIO_105=MCLK (sec_mi2s_mclk)
  - CODEC_I2C: I2C_SDA_CODEC / I2C_SCL_CODEC

The DTSI:
  - Registers the ES8388 as an I2C device on the CODEC_I2C bus
  - Overrides the mi2s1-playback-dai-link stub codec with ES8388
  - Adds active pinctrl states for MI2S1 (SCK, WS, DATA0, MCLK)
  - Adds a mi2s1-capture-dai-link for SECONDARY_MI2S_TX (capture path)

Note: GPIO_105 is used as MCLK. Full-duplex capture on DATA1 (also
GPIO_105) requires moving MCLK to GPIO_96 (pri_mi2s_mclk) or using
ES8388 as clock master — deferred to a follow-on patch.

Signed-off-by: Yen-Cheng Chou <yen@midoriwise.com>
---
diff --git a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi
new file mode 100644
index 000000000000..000000000001
--- /dev/null
+++ b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi
@@ -0,0 +1,105 @@
+// SPDX-License-Identifier: BSD-3-Clause
+/*
+ * AR6490QC01 Rev 0.1 — ES8388 audio codec bring-up
+ *
+ * ES8388 (U26) audio codec connections:
+ *   I2S:  GPIO_106=SCK, GPIO_107=DATA0, GPIO_108=WS, GPIO_105=MCLK
+ *   I2C:  I2C_SDA_CODEC / I2C_SCL_CODEC (CODEC_I2C bus)
+ *   Jack: Triple composite (LINE OUT / LINE IN / MIC IN)
+ *
+ * GPIO_105 conflict: this file uses GPIO_105 as sec_mi2s_mclk.
+ * Full-duplex (DATA1 on GPIO_105) requires moving MCLK to GPIO_96.
+ */
+
+&<I2C_BUS> {
+	es8388: codec@<ES8388_ADDR> {
+		compatible = "everest,es8388";
+		reg = <<ES8388_ADDR>>;
+		/* AVDD and DVDD are 3.3V always-on rails on AR6490QC01.
+		 * Use a suitable always-on regulator from the PM7325 tree,
+		 * or define a regulator-fixed node. Verify supply name before build. */
+		AVDD-supply = <&vreg_l2c_1p8>;
+		DVDD-supply = <&vreg_l2c_1p8>;
+		#sound-dai-cells = <0>;
+	};
+};
+
+&sound {
+	/*
+	 * Override the stub codec in the SECONDARY MI2S playback DAI link
+	 * defined in qcs6490-addons-rb3gen2.dtsi.
+	 */
+	mi2s1-playback-dai-link {
+		codec {
+			sound-dai = <&es8388>;
+		};
+	};
+
+	/*
+	 * Add SECONDARY MI2S capture DAI link (SoC ← ES8388 ADC).
+	 * Capture uses the same DATA0 line as playback; simultaneous
+	 * full-duplex is limited by the GPIO_105=MCLK constraint.
+	 */
+	mi2s1-capture-dai-link {
+		link-name = "MI2S-LPAIF-TX-SECONDARY";
+
+		cpu {
+			sound-dai = <&q6apmbedai SECONDARY_MI2S_TX>;
+		};
+
+		codec {
+			sound-dai = <&es8388>;
+		};
+	};
+};
+
+&tlmm {
+	mi2s1_data0_active: mi2s1-data0-active {
+		pins = "gpio107";
+		function = "mi2s1_data0";
+		drive-strength = <8>;
+		bias-disable;
+	};
+
+	mi2s1_mclk_active: mi2s1-mclk-active {
+		pins = "gpio105";
+		function = "sec_mi2s";
+		drive-strength = <8>;
+		bias-disable;
+	};
+
+	mi2s1_sclk_active: mi2s1-sclk-active {
+		pins = "gpio106";
+		function = "mi2s1_sck";
+		drive-strength = <8>;
+		bias-disable;
+	};
+
+	mi2s1_ws_active: mi2s1-ws-active {
+		pins = "gpio108";
+		function = "mi2s1_ws";
+		drive-strength = <8>;
+		bias-disable;
+	};
+};
+
+&q6apmbedai {
+	/*
+	 * Activate the MI2S1 pinctrl on Secondary MI2S open.
+	 * The sleep states are already defined in qcs6490-addons-rb3gen2.dtsi.
+	 */
+	pinctrl-names = "default", "sleep";
+	pinctrl-0 = <&mi2s1_data0_active
+		     &mi2s1_mclk_active
+		     &mi2s1_sclk_active
+		     &mi2s1_ws_active>;
+	pinctrl-1 = <&mi2s1_data0_sleep
+		     &mi2s1_mclk_sleep
+		     &mi2s1_sclk_sleep
+		     &mi2s1_ws_sleep>;
+};
diff --git a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
index 000000000002..000000000003 100644
--- a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
+++ b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
@@ -14,6 +14,7 @@
 #include "qcs6490-addons-rb3gen2.dtsi"
 #include "qcs6490-addons-ar6490qc01-usb2hub.dtsi"
 #include "qcs6490-addons-ar6490qc01-usb3hub.dtsi"
+#include "qcs6490-addons-ar6490qc01-audio.dtsi"
```

> **NOTE:** The `<I2C_BUS>` and `<ES8388_ADDR>` placeholders MUST be filled in with real values from Task 2 before this patch is applied. Do not use the patch as-is.

- [ ] **Step 2: Verify the I2C bus alias exists in the kernel DTS**

```bash
grep -n "i2c[0-9]\s*:" \
  /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work-shared/qcs6490-rb3gen2-vision-kit/kernel-source/arch/arm64/boot/dts/qcom/qcs6490-rb3gen2.dts \
  /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work-shared/qcs6490-rb3gen2-vision-kit/kernel-source/arch/arm64/boot/dts/qcom/yupik.dtsi 2>/dev/null \
  | head -20
```

Pick the correct `i2cN` alias that corresponds to CODEC_I2C.

- [ ] **Step 3: Verify the `mi2s1_data0` pin function name**

The function string must exactly match what the pinctrl driver expects:
```bash
grep -r "mi2s1_data0\|mi2s1_sck\|mi2s1_ws\|mi2s1_sclk" \
  /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work-shared/qcs6490-rb3gen2-vision-kit/kernel-source/drivers/pinctrl/ \
  | grep "\"mi2s" | head -10
```
If function names differ, update the `function` fields in the DTSI.

- [ ] **Step 4: Register the patch in bbappend**

Append to the existing `SRC_URI:append` in `linux-qcom-custom_6.6.bbappend`:
```
                   file://0004-ar6490qc01-es8388-audio-codec.patch \
```

- [ ] **Step 5: Commit**

```bash
git add layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch \
        layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend
git commit -m "meta-local: AR6490QC01 ES8388 audio codec DTS bring-up"
```

---

## Task 4: Build and Flash

**Files:** None (build + flash)

- [ ] **Step 1: Build the image**

```bash
cd /home/ycchou/bin/repo_tool && \
  MACHINE=qcs6490-rb3gen2-vision-kit DISTRO=qcom-wayland EXTRALAYERS=meta-local \
  source setup-environment && \
  bitbake qcom-multimedia-image
```

Watch for kernel compile errors. Common failures at this stage:
- `Unknown pin function` → fix function name strings in the DTSI
- `Cannot find I2C bus node` → wrong bus alias in the ES8388 node
- `Undefined reference SECONDARY_MI2S_TX` → check `dt-bindings/sound/qcom,q6afe.h` for the correct symbol

- [ ] **Step 2: Flash the image**

```bash
cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit/qcom-multimedia-image && \
  ~/bin/QDL_2.5_Linux_x64/qdl --storage ufs prog_firehose_ddr.elf rawprogram*.xml patch*.xml
```

- [ ] **Step 3: Verify ES8388 driver loaded**

Over UART console (115200 baud, `/dev/ttyUSB0`, login root / oelinux123):
```bash
dmesg | grep -i "es8328\|es8388\|es8316"
```
Expected: something like `es8328 <bus>-00<addr>: ASoC: registered DAI es8328-hifi`

If you see `probe deferred` or `failed`, check:
```bash
dmesg | grep -i "i2c\|probe"
```

- [ ] **Step 4: Verify ALSA card is present**

```bash
cat /proc/asound/cards
aplay -l
arecord -l
```
Expected: at least one card entry, with playback and capture PCM devices.

---

## Task 5: Playback Functional Test

**Files:** None (target testing)

- [ ] **Step 1: Generate a test tone WAV on the board**

```bash
# 5-second 1 kHz sine, 48000 Hz, 16-bit stereo
aplay --dump-hw-params -D hw:0,0 /dev/zero 2>&1 | head -20
```
This reveals the exact card/PCM indices and supported formats.

Then generate a test tone (busybox `sox` may not be available; use this shell approach):
```bash
dd if=/dev/urandom bs=1920 count=250 | \
  aplay -f S16_LE -r 48000 -c 2 -D hw:<card>,<pcm>
```
Or transfer a real WAV file to the board via SCP and play it:
```bash
aplay -D hw:<card>,<pcm> /tmp/test.wav
```

Connect a speaker or oscilloscope to LINE OUT (LOUT1/ROUT1 on the triple-jack).

- [ ] **Step 2: Confirm audible output or scope signal**

On the scope, look for a periodic waveform at LINE OUT. On a speaker, listen for audio.

- [ ] **Step 3: Check for xruns**

```bash
dmesg | grep -i "xrun\|underrun\|overrun\|qdsp\|lpass"
```
No xrun messages = clean playback path.

---

## Task 6: Investigate and Enable Full-Duplex Capture

**Files:** May modify `0004-ar6490qc01-es8388-audio-codec.patch`

> The GPIO_105 MCLK conflict must be resolved before true full-duplex is possible. This task investigates the options and applies the best one.

- [ ] **Step 1: Understand the conflict**

GPIO_105 is used as `sec_mi2s_mclk` (MCLK output to ES8388). For full-duplex, DATA1 (also GPIO_105 = `mi2s1_data1`) is needed for the second data direction.

**Option A — ES8388 as clock master (preferred):**
Configure ES8388 to generate BCLK + LRCK (it has an internal PLL). SoC becomes clock slave. This frees GPIO_105 as DATA1. Requires: change DAIFMT in machine driver or DTS, and ES8388 register config (CSREG = master mode).

**Option B — Use PRI_MI2S_MCLK (GPIO_96) as MCLK source:**
Route MCLK to ES8388 from GPIO_96 (`pri_mi2s_mclk`) instead of GPIO_105. GPIO_105 then becomes DATA1. Requires: rewire the MCLK path in DTS.

- [ ] **Step 2: Check if ES8388 DAI format can be set in DTS**

```bash
grep -rn "dai-format\|daifmt\|CBM_CFM\|CBS_CFS" \
  /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/work-shared/qcs6490-rb3gen2-vision-kit/kernel-source/sound/soc/qcom/sc8280xp.c
```

- [ ] **Step 3: Attempt capture on DATA0 first (simplest)**

Even with GPIO_105 as MCLK, the ES8388 can do half-duplex. Test capture using DATA0:
```bash
arecord -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 -d 5 /tmp/capture.wav
aplay /tmp/capture.wav
```
If this works, it confirms the capture path is functional (just not simultaneously with playback).

- [ ] **Step 4: Apply the chosen fix to the DTSI**

**If Option A (ES8388 as master):** In the DTSI, add to the mi2s1-playback/capture dai-links:
```dts
mi2s1-playback-dai-link {
    dai-format = "i2s";
    bitclock-master = <&es8388>;
    frame-master = <&es8388>;
    ...
};
```
And update the active pinctrl to include GPIO_105 as `mi2s1_data1` instead of MCLK.

**If Option B (GPIO_96 MCLK):** Change the DTSI `mi2s1_mclk_active` pins to `gpio96`, function to `pri_mi2s_mclk`, and add `mi2s1_data1_active` for GPIO_105.

- [ ] **Step 5: Rebuild, reflash, and test simultaneous playback+capture**

```bash
# Terminal 1: playback
aplay -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 /tmp/test.wav &

# Terminal 2: capture
arecord -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 -d 5 /tmp/capture.wav
```

Both commands should run concurrently without error.

- [ ] **Step 6: Commit the fix**

```bash
git add layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch
git commit -m "meta-local: AR6490QC01 ES8388 full-duplex: resolve GPIO_105 MCLK conflict"
```

---

## Task 7: PipeWire Integration Verification

**Files:** None (target testing — PipeWire is already in the image)

- [ ] **Step 1: Confirm PipeWire is running**

```bash
systemctl status pipewire pipewire-pulse 2>/dev/null || \
  ps aux | grep -i pipe
```
If PipeWire is not present, check for PulseAudio: `pactl info`.

- [ ] **Step 2: List PipeWire nodes**

```bash
pw-cli list-objects | grep -A3 -i "es8328\|es8388\|secondary\|mi2s"
```
Expected: two nodes — one Sink (playback) and one Source (capture).

If nodes are missing, check for UCM (Use-Case Manager) config issues:
```bash
ls /usr/share/alsa/ucm2/
```

- [ ] **Step 3: Playback test via PipeWire**

```bash
pw-play /tmp/test.wav
```
Audio should be heard on LINE OUT.

- [ ] **Step 4: Capture test via PipeWire**

```bash
pw-record --target <node-id> /tmp/pw-capture.wav &
sleep 5 && kill %1
pw-play /tmp/pw-capture.wav
```

- [ ] **Step 5: Live loopback test**

```bash
pw-loopback --capture-props "node.name=alsa_input.es8388" \
            --playback-props "node.name=alsa_output.es8388" &
```
Speak into MIC IN — hear your voice on LINE OUT.

- [ ] **Step 6: Final verification checklist**

```bash
# ALSA card present
cat /proc/asound/cards

# Both PCM directions visible
aplay -l && arecord -l

# PipeWire sees sink + source
pw-cli list-objects | grep -c "Media.Class"

# No kernel errors during audio operation
dmesg | grep -i "error\|fail\|xrun\|lpass\|afe\|qdsp" | grep -i audio
```

All checks should pass cleanly.

---

## Troubleshooting Reference

| Symptom | First check |
|---|---|
| `es8328: probe deferred` | Wrong I2C bus or address in DTS; run `i2cdetect -l` and probe each bus |
| `aplay: no soundcards found` | `dmesg \| grep snd` — machine driver didn't match DT compatible |
| Playback starts but no audio | Check DAPM routes in `/proc/asound/card*/dapm/` — ES8388 output widgets may be powered off |
| xrun on playback | Increase ALSA period size: `aplay --period-size=4096` |
| `SECONDARY_MI2S_TX` symbol undefined | Check `dt-bindings/sound/qcom,q6afe.h` — symbol may be `SECONDARY_MI2S_TX_0` on this kernel |
| PipeWire doesn't see the card | Check UCM profile: `aplay -l` must work first; PipeWire uses ALSA |
| Full-duplex fails after Task 6 | Check GPIO_105 function: active state must be either `mi2s1_sclk` (MCLK) OR `mi2s1_data1` (DATA1), not both |
