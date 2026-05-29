# ES8388 Audio Codec Bring-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bring up the ES8388 I2S audio codec on the AR6490QC01 carrier board: enable the kernel driver, wire the Device Tree, and verify full-duplex playback + capture visible to PipeWire.

**Architecture:** Add a new kernel patch (`0004-ar6490qc01-es8388-audio-codec.patch`) that creates `qcs6490-addons-ar6490qc01-audio.dtsi` and includes it in `qcs6490-addons-ar6490qc01.dts`. The DTSI enables `i2c11` for ES8388 control, overrides the existing Primary MI2S DAI links (stub codec → ES8388), and moves MI2S0 pinctrl from `msm_stub_codec` to `&sound`. A `.cfg` kernel config fragment enables `SND_SOC_ES8328_I2C`.

**Tech Stack:** Linux 6.6 kernel (`kernel.qclinux.1.0.r1-rel`), Yocto `meta-local` bbappend, ALSA/ASoC (`sc8280xp.c` machine driver, `es8328-i2c.c` codec driver), `q6apmbedai` LPASS DAI, PipeWire (qcom-wayland distro).

---

## Verified Hardware Facts (from AR6490QC01-01_20250812.asc netlist)

| Item | Value | Source |
|---|---|---|
| I2S bus | **Primary MI2S (MI2S_0)** — NOT Secondary | Netlist: SM_GPIO_96-100 |
| MCLK | GPIO_96 (`pri_mi2s`) | SM_GPIO_96 → R249 → U26.1 (MCLK) |
| BCLK/SCK | GPIO_97 (`mi2s0_sck`) | SM_GPIO_97 → R250 → U26.5 (SCLK) |
| DATA0 (TX, playback) | GPIO_98 (`mi2s0_data0`) | SM_GPIO_98 → R251 → U26.8 (SDIN) |
| DATA1 (RX, capture) | GPIO_99 (`mi2s0_data1`) | SM_GPIO_99 → R252 → U26.6 (SDOUT) |
| LRCK/WS | GPIO_100 (`mi2s0_ws`) | SM_GPIO_100 → R253 → U26.7 (LRCK) |
| Full duplex | **Yes, no conflict** — MCLK on GPIO_96, data on separate GPIO_98/99 | — |
| Codec I2C SDA | GPIO_44 (`qup13`) | SoM pad T13 → i2c11 |
| Codec I2C SCL | GPIO_45 (`qup13`) | SoM pad U12 → i2c11 |
| I2C DT node | `i2c11` at `0xa8c000` (QUP_1 SE3) | `sc7280.dtsi:1798` |
| ES8388 I2C address | **0x11** | R189=10K to VCC, R197=NI |
| AVDD/DVDD supply | `upd_3p3_vreg` (3.3V, already in addons DTSI) | AVDD3V3_CODEC net |

---

## What Already Exists in Kernel Tree

**`qcs6490-addons-rb3gen2.dtsi`** (NOT modified by this plan):
- `mi2s-playback-dai-link` → `PRIMARY_MI2S_RX` → `msm_stub_codec 0` — **we override the codec**
- `mi2s-capture-dai-link` → `PRIMARY_MI2S_TX` → `msm_stub_codec 1` — **we override the codec**
- `msm_stub_codec` has `pinctrl-1 = "mi2s_aud_active"` referencing `mi2s0_data0/1/mclk/sclk/ws`
- Sleep pinctrl for MI2S0 (`mi2s0_*_sleep`) in `&tlmm`

**`sc7280.dtsi`** (base platform, not modified):
- Active pinctrl states `mi2s0_data0`, `mi2s0_data1`, `mi2s0_mclk`, `mi2s0_sclk`, `mi2s0_ws`
- `i2c11` node (`status = "disabled"`) with `pinctrl-0 = <&qup_i2c11_data_clk>` already wired
- `qup_i2c11_data_clk` pinctrl: GPIO_44/45, function `qup13`

---

## File Map

| File | Action | Purpose |
|---|---|---|
| `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg` | **Create** | Kernel config fragment |
| `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch` | **Create** | DTS changes: new DTSI + DTS include |
| `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend` | **Modify** | Register patch and cfg fragment |

The patch creates one new kernel file:
- `arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi`

And modifies:
- `arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts` — adds the audio DTSI include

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

- [ ] **Step 2: Add the cfg fragment to the bbappend**

Edit `layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend`:
```
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch \
                   file://0002-ar6490qc01-gl852g-usb2-hub-bringup.patch \
                   file://0003-ar6490qc01-pcie1-drop-qps615.patch \
                   file://0004-ar6490qc01-es8388-audio-codec.patch \
                   file://es8388.cfg \
                   "

KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/es8388.cfg"
```

- [ ] **Step 3: Commit**

```bash
git add layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/es8388.cfg \
        layers/meta-local/recipes-kernel/linux/linux-qcom-custom_6.6.bbappend
git commit -m "meta-local: enable ES8328/ES8388 I2C codec kernel driver"
```

---

## Task 2: Write the Audio DTSI Patch

**Files:**
- Create: `layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch`

- [ ] **Step 1: Write the patch file**

Create the file exactly as shown below. All values are final — no placeholders.

```
From: Yen-Cheng Chou <yen@midoriwise.com>
Date: Thu, 29 May 2026 00:00:00 +0000
Subject: [PATCH] arm64: dts: qcom: AR6490QC01: add ES8388 audio codec

Add qcs6490-addons-ar6490qc01-audio.dtsi to bring up the ES8388
I2S audio codec on the Midoriwise AR6490QC01 Rev 0.1 carrier board.

Hardware connections (from AR6490QC01-01_20250812.asc netlist):
  Primary MI2S (MI2S_0):
    GPIO_96  = MCLK    (pri_mi2s)   -> ES8388 MCLK (U26.1)
    GPIO_97  = SCK     (mi2s0_sck)  -> ES8388 SCLK (U26.5)
    GPIO_98  = DATA0   (mi2s0_data0)-> ES8388 SDIN (U26.8, SoC TX = playback)
    GPIO_99  = DATA1   (mi2s0_data1)-> ES8388 SDOUT(U26.6, SoC RX = capture)
    GPIO_100 = WS      (mi2s0_ws)   -> ES8388 LRCK (U26.7)
  CODEC I2C (QUP_1 SE3 = i2c11, 0xa8c000):
    GPIO_44 (SDA), GPIO_45 (SCL), I2C addr 0x11
    (R189=10K pull-up to VCC_CODEC, R197=NI)

The DTSI:
  - Enables i2c11 and registers ES8388 at 0x11
  - Overrides the Primary MI2S DAI link codec nodes (stub -> ES8388)
  - Moves MI2S0 pinctrl activation from msm_stub_codec to &sound

Full-duplex is natively supported: MCLK on GPIO_96 does not conflict
with DATA0/DATA1 on GPIO_98/99.

Signed-off-by: Yen-Cheng Chou <yen@midoriwise.com>
---
diff --git a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi
new file mode 100644
index 000000000000..000000000001
--- /dev/null
+++ b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01-audio.dtsi
@@ -0,0 +1,85 @@
+// SPDX-License-Identifier: BSD-3-Clause
+/*
+ * AR6490QC01 Rev 0.1 — ES8388 audio codec bring-up
+ *
+ * ES8388 (U26) connections (from AR6490QC01-01_20250812.asc):
+ *   Primary MI2S:  GPIO_96=MCLK, GPIO_97=SCK, GPIO_98=DATA0(TX),
+ *                  GPIO_99=DATA1(RX), GPIO_100=WS
+ *   CODEC I2C:     GPIO_44=SDA, GPIO_45=SCL (i2c11, addr 0x11)
+ *   Jack:          Triple composite (LINE OUT / LINE IN / MIC IN)
+ */
+
+/* Enable CODEC I2C bus (QUP_1 SE3, disabled by default in sc7280.dtsi) */
+&i2c11 {
+	clock-frequency = <400000>;
+	status = "okay";
+
+	es8388: codec@11 {
+		compatible = "everest,es8388";
+		reg = <0x11>;
+		AVDD-supply = <&upd_3p3_vreg>;
+		DVDD-supply = <&upd_3p3_vreg>;
+		#sound-dai-cells = <0>;
+	};
+};
+
+&sound {
+	/*
+	 * Override the Primary MI2S playback DAI link defined in
+	 * qcs6490-addons-rb3gen2.dtsi: replace msm_stub_codec with ES8388.
+	 */
+	mi2s-playback-dai-link {
+		codec {
+			sound-dai = <&es8388>;
+		};
+	};
+
+	/*
+	 * Override the Primary MI2S capture DAI link: replace stub codec.
+	 */
+	mi2s-capture-dai-link {
+		codec {
+			sound-dai = <&es8388>;
+		};
+	};
+
+	/*
+	 * Move MI2S0 pinctrl from msm_stub_codec (which no longer owns the
+	 * Primary MI2S DAI links) to the sound card so the LPASS platform
+	 * activates the pins when a stream opens.
+	 *
+	 * Active states (mi2s0_data0/1/mclk/sclk/ws) are defined in sc7280.dtsi.
+	 * Sleep states (mi2s0_*_sleep) are defined in qcs6490-addons-rb3gen2.dtsi.
+	 */
+	pinctrl-names = "default", "mi2s_aud_active", "mi2s_aud_sleep";
+	pinctrl-0 = <&mi2s0_data0_sleep &mi2s0_data1_sleep &mi2s0_mclk_sleep
+		     &mi2s0_sclk_sleep &mi2s0_ws_sleep>;
+	pinctrl-1 = <&mi2s0_data0 &mi2s0_data1 &mi2s0_mclk
+		     &mi2s0_sclk &mi2s0_ws>;
+	pinctrl-2 = <&mi2s0_data0_sleep &mi2s0_data1_sleep &mi2s0_mclk_sleep
+		     &mi2s0_sclk_sleep &mi2s0_ws_sleep>;
+};
+
+/*
+ * Remove MI2S0 pinctrl from msm_stub_codec now that &sound owns it.
+ * Keep stub codec registered (used for TDM and Secondary MI2S links)
+ * but strip the Primary MI2S pin management.
+ */
+&msm_stub_codec {
+	pinctrl-names = "default", "mi2s_aud_active", "mi2s_aud_sleep";
+	pinctrl-0 = <&mi2s1_data0_sleep &mi2s1_mclk_sleep
+		     &mi2s1_sclk_sleep &mi2s1_ws_sleep>;
+	pinctrl-1 = <&mi2s1_data0 &mi2s1_mclk &mi2s1_sclk &mi2s1_ws>;
+	pinctrl-2 = <&mi2s1_data0_sleep &mi2s1_mclk_sleep
+		     &mi2s1_sclk_sleep &mi2s1_ws_sleep>;
+};
diff --git a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
index 000000000002..000000000003 100644
--- a/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
+++ b/arch/arm64/boot/dts/qcom/qcs6490-addons-ar6490qc01.dts
@@ -14,4 +14,5 @@
 #include "qcs6490-addons-rb3gen2.dtsi"
 #include "qcs6490-addons-ar6490qc01-usb2hub.dtsi"
 #include "qcs6490-addons-ar6490qc01-usb3hub.dtsi"
+#include "qcs6490-addons-ar6490qc01-audio.dtsi"
```

- [ ] **Step 2: Commit**

```bash
git add layers/meta-local/recipes-kernel/linux/linux-qcom-custom-6.6/0004-ar6490qc01-es8388-audio-codec.patch
git commit -m "meta-local: AR6490QC01 ES8388 audio codec DTS bring-up"
```

---

## Task 3: Build and Flash

**Files:** None (build + flash operations)

- [ ] **Step 1: Build the image**

```bash
cd /home/ycchou/bin/repo_tool && \
  MACHINE=qcs6490-rb3gen2-vision-kit DISTRO=qcom-wayland EXTRALAYERS=meta-local \
  source setup-environment && \
  bitbake qcom-multimedia-image
```

Watch for compile errors. Common failures at this stage:
- `qcs6490-addons-ar6490qc01-audio.dtsi: Unknown node 'es8388'` — the ES8388 node is referenced before i2c11 is defined; check include order
- `error: 'upd_3p3_vreg' undeclared` — `upd_3p3_vreg` is in `qcs6490-addons-rb3gen2.dtsi` which is included before the audio DTSI; should not happen
- `pinctrl state not found` — verify the sleep state label names match those in `qcs6490-addons-rb3gen2.dtsi`

- [ ] **Step 2: Flash the image**

```bash
cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit/qcom-multimedia-image && \
  ~/bin/QDL_2.5_Linux_x64/qdl --storage ufs prog_firehose_ddr.elf rawprogram*.xml patch*.xml
```

---

## Task 4: Verify Driver and ALSA Enumeration

**Files:** None (target verification over UART console, `/dev/ttyUSB0`, 115200 baud, login root / oelinux123)

- [ ] **Step 1: Verify ES8388 driver probe**

```bash
dmesg | grep -i "es8328\|es8388\|es8316"
```
Expected: `es8328 11-0011: ASoC: registered DAI es8328-hifi`

If you see `probe deferred`:
```bash
dmesg | grep -i "i2c\|11-0011"
```
The `11-0011` address means bus 11, address 0x11 — confirms i2c11 is active.

- [ ] **Step 2: Verify i2c11 is enumerated**

```bash
ls /sys/bus/i2c/devices/ | grep "11-"
```
Expected: `11-0011` (ES8388 at address 0x11 on i2c11)

- [ ] **Step 3: Verify ALSA card**

```bash
cat /proc/asound/cards
aplay -l
arecord -l
```
Expected: a card entry for the ES8388, with at least one playback PCM and one capture PCM device.

If no card appears, check machine driver binding:
```bash
dmesg | grep -i "qcs6490\|sndcard\|sc8280xp\|snd_soc"
```

---

## Task 5: Playback Functional Test

**Files:** None (target testing)

- [ ] **Step 1: Find the correct ALSA device**

```bash
aplay --dump-hw-params -D hw:0,0 /dev/zero 2>&1 | head -5
```

If card 0 PCM 0 doesn't respond, try other combinations:
```bash
aplay -l
# Note the card number (e.g., card 1) and device number (e.g., device 0)
```

- [ ] **Step 2: Play a test tone through LINE OUT**

Transfer a WAV file to the board via SCP (from host):
```bash
scp /path/to/test.wav root@<board-ip>:/tmp/test.wav
```

Or generate noise on the board:
```bash
aplay -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 /dev/urandom &
sleep 3 && kill %1
```

Connect a speaker or oscilloscope to LINE OUT (LOUT1/ROUT1 on the triple-jack connector).

- [ ] **Step 3: Confirm audio output**

On a scope: periodic waveform visible at LINE OUT.  
On a speaker: audible audio (noise or recognizable content from WAV).

- [ ] **Step 4: Check for xruns**

```bash
dmesg | grep -i "xrun\|underrun\|overrun\|qdsp\|lpass"
```
No xrun messages = clean playback.

---

## Task 6: Capture Functional Test

**Files:** None (target testing)

- [ ] **Step 1: Record 5 seconds from MIC IN**

Connect a microphone or audio source to MIC IN (triple-jack, mic channel):
```bash
arecord -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 -d 5 /tmp/capture.wav
```

- [ ] **Step 2: Verify the captured file**

```bash
ls -la /tmp/capture.wav
# Should be ~960000 bytes for 5s 16-bit 48kHz stereo
aplay /tmp/capture.wav
```
If audio source was present at MIC IN: captured file should play back audibly.

- [ ] **Step 3: Test simultaneous full-duplex**

```bash
aplay -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 /tmp/test.wav &
arecord -D hw:<card>,<pcm> -f S16_LE -r 48000 -c 2 -d 5 /tmp/capture_fdx.wav
```
Both should run without error. GPIO_98 (TX/playback) and GPIO_99 (RX/capture) are independent lines so true simultaneous duplex is supported.

---

## Task 7: PipeWire Integration Verification

**Files:** None (target testing)

- [ ] **Step 1: Confirm PipeWire is running**

```bash
systemctl status pipewire pipewire-pulse 2>/dev/null || ps aux | grep pipewire
```

- [ ] **Step 2: List PipeWire audio nodes**

```bash
pw-cli list-objects | grep -A3 -i "es8328\|es8388\|primary\|mi2s"
```
Expected: at least two nodes — one Sink (playback) and one Source (capture).

- [ ] **Step 3: Playback via PipeWire**

```bash
pw-play /tmp/test.wav
```
Audio should be heard on LINE OUT.

- [ ] **Step 4: Capture via PipeWire**

```bash
pw-record --target <capture-node-id> /tmp/pw-capture.wav &
sleep 5 && kill %1
pw-play /tmp/pw-capture.wav
```

- [ ] **Step 5: Final checklist**

```bash
# ALSA card visible
cat /proc/asound/cards

# Both directions enumerated
aplay -l && arecord -l

# PipeWire has sink + source
pw-cli list-objects | grep -c "Audio"

# No kernel errors during audio operation
dmesg | grep -iE "(error|fail|xrun|afe.*error)" | grep -iv "boot\|module"
```

All checks should pass cleanly.

---

## Troubleshooting Reference

| Symptom | First check |
|---|---|
| `11-0011: probe failed` | i2c11 not enumerated; check `ls /sys/bus/i2c/` for bus 11; verify `&i2c11 { status = "okay"; }` compiled in |
| `i2c11` absent from `/sys/bus/i2c/` | `dmesg \| grep a8c000` — if no match, i2c11 node not activated; check DTB was rebuilt and flashed |
| `aplay: no soundcards found` | `dmesg \| grep snd_soc` — machine driver `sc8280xp.c` may have failed to match `qcom,qcs6490-rb3gen2-sndcard` compatible |
| Playback starts but no audio | Check DAPM: `cat /proc/asound/card*/dapm/` — ES8388 DAC/output widgets may be powered off; check ALSA mixer settings with `alsamixer` |
| Capture PCM opens but returns silence | Check DAPM capture path; try `amixer sset 'Left PGA Mux' 'Differential'` to route MIC IN through ADC |
| `pinctrl state mi2s_aud_active not found` on `&sound` | The sound card node may not support named pinctrl states in this driver version; move pinctrl to `&msm_stub_codec` only |
| xrun on playback | Increase ALSA buffer: `aplay --buffer-size=16384 --period-size=4096` |
| PipeWire missing nodes | Check UCM config: `ls /usr/share/alsa/ucm2/`; may need a UCM profile for ES8388 |
| `upd_3p3_vreg` regulator not found at build | Add `regulator-fixed` node for 3.3V in audio DTSI as fallback |
