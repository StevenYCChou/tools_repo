# ES8388 Audio Codec Bring-up — AR6490QC01

## Hardware Context

| Item | Value |
|---|---|
| Codec IC | ES8388 (U26, Everest Semiconductor) |
| Audio data bus | **Primary MI2S (MI2S_0)** |
| MI2S GPIOs | MCLK=GPIO_96, SCK=GPIO_97, DATA0=GPIO_98(TX), DATA1=GPIO_99(RX), WS=GPIO_100 |
| Control bus | i2c11 (QUP_1 SE3, 0xa8c000, GPIO_44=SDA, GPIO_45=SCL) |
| I2C signals | I2C_SDA_CODCE=SoM pad T13, I2C_SCL_CODCE=SoM pad U12 (2.2 kΩ pull-up) |
| ES8388 I2C address | **0x11** (R189=10K pull-up to VCC, R197=NI) |
| Audio jack | Triple composite (LINE IN, LINE OUT via LOUT1/ROUT1, MIC IN) |
| Headphone detect | HFD_L → ES8388 HPD (pin 19) |
| Power rails | VCC_CODEC=4.2V, AVDD3V3_CODEC=3.3V, DVDD=3.3V |

---

### REQ-001: Kernel driver enablement

**User Story**
As a BSP developer, I want the ES8388 ALSA codec driver and the Qualcomm Secondary MI2S DAI driver compiled and loaded on boot, so that the audio subsystem has a software interface to the hardware.

**EARS Requirements**
1. [Ubiquitous] The Yocto kernel configuration shall enable `CONFIG_SND_SOC_ES8316` (ES8388 family codec driver).
2. [Ubiquitous] The Yocto kernel configuration shall enable `CONFIG_SND_SOC_QCOM_MI2S` and any Secondary MI2S DAI dependency for QCS6490/SM7225.
3. [Event-driven] When the kernel boots, the ES8388 codec driver shall bind to the I2C device node without producing an error in dmesg.
4. [Event-driven] When the kernel boots, the Secondary MI2S platform driver shall register without producing an error in dmesg.

**Acceptance Criteria**
- [ ] Given a clean boot, when `dmesg | grep -i es8388` is run, then no `probe failed` or `deferred` errors appear.
- [ ] Given a clean boot, when `dmesg | grep -i mi2s` is run, then the Secondary MI2S DAI is listed as registered.
- [ ] Given a clean boot, when `cat /proc/asound/cards` is run, then at least one ALSA card is present.

**Open Questions**
- Confirm exact kernel driver name for ES8388 on this kernel version (may be `es8316` or `es8388` depending on driver split in-tree).
- Confirm which Qualcomm MI2S Kconfig symbol is required for SM7225 / QCS6490 LPASS.

**Priority**: Must

---

### REQ-002: Device Tree — codec I2C node

**User Story**
As a BSP developer, I want the ES8388 registered as an I2C device on the correct CODEC_I2C bus, so that the driver can read/write codec registers over I2C.

**EARS Requirements**
1. [Ubiquitous] The Device Tree shall declare an ES8388 codec node on the CODEC_I2C QUP I2C controller.
2. [Ubiquitous] The ES8388 node shall specify the correct 7-bit I2C address (0x10 or 0x11 per ADDR pin wiring).
3. [Event-driven] When the I2C bus is scanned (`i2cdetect`), the ES8388 shall respond at its configured address.

**Acceptance Criteria**
- [ ] Given the DTS is applied, when `i2cdetect -y <bus>` is run on the CODEC_I2C bus, then a device ACKs at the ES8388 address.
- [ ] Given the driver is loaded, when `i2cdump -y <bus> <addr>` is run, then codec register 0x00 returns a non-zero, non-FF value (indicating live read).

**Open Questions**
- Identify the QUP SE number and `/dev/i2c-N` bus index for CODEC_I2C (I2C_SDA_CODEC / I2C_SCL_CODEC signals). The GPIO numbers are not yet confirmed in the wiki — check the schematic directly or probe with `i2cdetect -l`.
- Confirm ES8388 I2C address: 0x10 (ADDR=GND) or 0x11 (ADDR=VDD) — check schematic p.11 ADDR pin wiring.

**Priority**: Must

---

### REQ-003: Device Tree — Secondary MI2S DAI link

**User Story**
As a BSP developer, I want a machine-driver DAI link connecting the QCS6490 Secondary MI2S to the ES8388 codec, so that the kernel audio graph is complete and ALSA PCM devices are created.

**EARS Requirements**
1. [Ubiquitous] The Device Tree (or board overlay) shall declare a `sound` node with a DAI link pairing `qcom,sec-mi2s-rx` / `qcom,sec-mi2s-tx` CPU DAIs to the ES8388 codec DAI.
2. [Ubiquitous] The pinctrl for Secondary MI2S shall configure GPIO_106 (SCK), GPIO_107 (DATA0), GPIO_108 (WS), and the MCLK GPIO with drive-strength 8 mA and bias-disable in the active state.
3. [Ubiquitous] The pinctrl sleep state for those GPIOs shall set drive-strength 2 mA and bias-pull-down.
4. [Event-driven] When the sound card is probed, `aplay -l` shall list at least one playback PCM device and `arecord -l` shall list at least one capture PCM device attributed to the ES8388.

**Acceptance Criteria**
- [ ] Given the DTS is applied and the system booted, when `aplay -l` is run, then a PCM device named or attributed to the ES8388 / Secondary MI2S appears.
- [ ] Given the DTS is applied and the system booted, when `arecord -l` is run, then a capture PCM device appears.
- [ ] Given the DTS is applied, when `cat /proc/asound/card*/pcm*/info` is run, then stream direction shows both playback and capture entries.

**Open Questions**
- Confirm the MCLK GPIO: I2S1_MCLK_M0_CODEC may route to GPIO_96 (PRI_MI2S_MCLK, no conflicts) or GPIO_105 (SEC_MI2S_MCLK, conflicts with MI2S1_DATA1). This determines whether full-duplex is possible on Secondary MI2S alone or requires MCLK from the primary bank.
- Determine whether an existing Qualcomm QCS6490 machine driver can be extended, or whether a new `snd_soc_card` entry must be added to meta-local.

**Priority**: Must

---

### REQ-004: Playback functional test

**User Story**
As a developer, I want to play a WAV file through the LINE OUT jack, so that I can confirm the full TX path (SoC LPASS → Secondary MI2S → ES8388 DAC → LOUT1/ROUT1) is working.

**EARS Requirements**
1. [Event-driven] When `aplay -D hw:<card>,<pcm> test.wav` is executed with a 1 kHz sine WAV, the ES8388 shall output audible audio on LOUT1/ROUT1 within 2 seconds of command start.
2. [If] If the PCM device is busy or the card index is wrong, then `aplay` shall return a descriptive error message without crashing.

**Acceptance Criteria**
- [ ] Given LINE OUT is connected to a speaker or scope, when `aplay` plays a 1 kHz 16-bit 48 kHz stereo WAV, then audio is audible / visible on the scope with no distortion artifacts.
- [ ] Given the test runs end-to-end, when `dmesg` is checked during playback, then no LPASS underrun or xrun errors appear.

**Priority**: Must

---

### REQ-005: Capture functional test

**User Story**
As a developer, I want to record audio from MIC IN into a WAV file, so that I can confirm the full RX path (MIC1_L/R → ES8388 ADC → Secondary MI2S → SoC LPASS) is working.

**EARS Requirements**
1. [Event-driven] When `arecord -D hw:<card>,<pcm> -d 5 capture.wav` is executed with a microphone connected to MIC IN, the ES8388 shall capture 5 seconds of audio into `capture.wav`.
2. [Ubiquitous] The captured file shall be playable and contain non-silent audio when a sound source is present at MIC IN.
3. [If] If no microphone is connected, then the captured file shall still be a valid WAV file (silence is acceptable).

**Acceptance Criteria**
- [ ] Given a microphone at MIC IN, when `arecord` runs for 5 seconds, then `capture.wav` is non-empty, valid, and audible when played back.
- [ ] Given the test runs end-to-end, when `dmesg` is checked, then no LPASS overrun or xrun errors appear.

**Priority**: Must

---

### REQ-006: Userspace audio stack integration

**User Story**
As a developer, I want PipeWire (or PulseAudio if PipeWire is not in the image) to automatically detect the ES8388 sound card, so that higher-level audio applications can use it without raw ALSA access.

**EARS Requirements**
1. [Event-driven] When PipeWire starts, it shall enumerate the ES8388 ALSA card as a sink (playback) and source (capture) node.
2. [Ubiquitous] The `pw-cli list-objects` (or `pactl list`) output shall include both a sink and a source corresponding to the ES8388.
3. [Where PipeWire is the audio server] The system shall route default audio sink and source to the ES8388 if it is the only audio device.

**Acceptance Criteria**
- [ ] Given PipeWire is running, when `pw-cli list-objects | grep -i es8388` is run, then at least two nodes appear (sink + source).
- [ ] Given PipeWire is running, when `pw-play test.wav` is used, then audio plays audibly through LINE OUT.
- [ ] Given PipeWire is running, when `pw-record -` is piped to `pw-play -`, then a live loopback from MIC IN to LINE OUT is heard.

**Open Questions**
- Confirm whether the qcom-wayland distro image includes PipeWire or PulseAudio, and which UCM (Use-Case Manager) profile path applies for ES8388.

**Priority**: Must
