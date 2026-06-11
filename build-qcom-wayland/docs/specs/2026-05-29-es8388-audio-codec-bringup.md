# ES8388 Audio Codec Bring-up — AR6490QC01

## Hardware Context

| Item | Value |
|---|---|
| Codec IC | ES8388 (U26, Everest Semiconductor) |
| Audio data bus | **Primary MI2S (MI2S_0)** — hw:0,3, `MI2S-LPAIF-RX-PRIMARY es8328-hifi-analog-3` |
| MI2S GPIOs | MCLK=GPIO_96, SCK=GPIO_97, DATA0=GPIO_98(TX), DATA1=GPIO_99(RX), WS=GPIO_100 |
| Control bus | i2c11 (QUP_1 SE3, 0xa8c000), I2C address **0x11** |
| Audio jack | LINE OUT via LOUT2/ROUT2 (CN6); MIC IN; LINE IN |
| Power rails | VCC_CODEC=4.2V (always-on R190/VREG_GPIO_1P8), AVDD3V3=3.3V |

---

## AudioReach Stack Architecture

The QCS6490 audio stack is fully AudioReach-based. Understanding the complete layering is
essential to avoid low-level hacks that fight the framework's design.

```
Application (PipeWire / aplay)
    │
    │  PAL API (qcom-pal / audioreach-pal)
    │    ├── reads resourcemanager_QCS6490_RB3Gen2.xml   → maps PAL device → ALSA backend name
    │    ├── reads usecaseKvManager.xml                  → maps PAL device → GKV (Graph Key Vector)
    │    └── reads backend_conf.xml                      → validates backend rate/channel/bits
    │
    │  AGM — Audio Graph Manager (qcom-agm / audioreach-graphmgr)
    │    ├── reads card-defs.xml / snd_card_def.xml      → registers AGM PCM/mixer ALSA devices
    │    └── creates "<backend> metadata" mixer controls  ← PAL writes graph metadata here
    │
    │  ARGS — AudioReach Graph Services (qcom-args / audioreach-graphservices)
    │    ├── GSL (Graph Services Layer)                  → manages ADSP graph lifecycle via FASTRPC
    │    └── reads acdb_cal.acdb (audioreach-conf.git)   → ACDB binary: ADSP module chain per GKV
    │
    │  LPASS kernel driver + FASTRPC
    │
    └─▶ MI2S-LPAIF-RX-PRIMARY → ES8388 DAC → LOUT2/ROUT2 → CN6
```

### Configuration files and their ownership

| File | Format | Edit tool | Purpose |
|---|---|---|---|
| `resourcemanager_QCS6490_RB3Gen2.xml` | XML (text) | sed / editor | PAL device → ALSA backend mapping |
| `usecaseKvManager.xml` | XML (text) | sed / editor | PAL device → GKV (ACDB lookup key) |
| `backend_conf.xml` | XML (text) | sed / editor | Valid backends and their parameters |
| `mixer_paths_QCS6490_RB3Gen2.xml` | XML (text) | editor | ALSA mixer control sequences per path |
| `card-defs.xml` | XML (text) | editor | AGM ALSA card device layout |
| `acdb_cal.acdb` | Binary | **QACT on Windows** | ADSP module chains per GKV |
| `kvh2xml.h` | C header (text) | editor | GKV key/value constant definitions |

**QACT is only required to define new ADSP graph topologies in the ACDB binary.**
All routing configuration above the ADSP graph layer is text-based and fully open.

### Why QACT can be avoided for this bring-up

The ACDB binary encodes *which ADSP modules* are chained together for a given use case,
not *which physical backend* they route to. The physical backend binding (MI2S PRIMARY vs.
SECONDARY vs. CODEC_DMA) is partially controlled by GKV selection in PAL XML config files.

The RB3Gen2 ACDB (`audioreach-conf.git` commit `25f1313`, Feb 2026) already contains
`HDMI_I2S (GKV 0xA2000010)` graphs for LL and DeepBuffer playback. Those graphs use
MI2S as their data transport. However, the specific backend endpoint they target
(MI2S-LPAIF-RX-**SECONDARY**) is determined by the PAL configs introduced in PAL commit
`184784b5` — confirming HDMI_I2S targets SECONDARY on RB3Gen2.

For MI2S-LPAIF-RX-**PRIMARY** (our ES8388), a clean QACT-free path is:

1. Use `SPEAKER_I2S (GKV 0xA200000E)` in `usecaseKvManager.xml` — there is no ACDB entry
   for this GKV in the RB3Gen2 binary. When `streamDeviceKV.size() == 0`, PAL skips
   ACDB metadata push entirely and proceeds to open the PCM device directly.
2. Fix the `PAL_FATAL` call in `SessionAlsaUtils.cpp` — Qualcomm already applied this fix
   in their `audio-platform-arintf.*` branches (`5cfdb4a9`). A 2-line targeted patch
   in the bbappend legitimately cherry-picks this upstream fix.
3. Enable AGM (`qcom-agm`) so its ALSA mixer plugin registers the backend metadata controls.
   This is the architecturally correct path; AGM creates the controls PAL expects.

---

### REQ-001: Kernel driver enablement ✅ DONE

**User Story**
As a BSP developer, I want the ES8388 ALSA codec driver and Primary MI2S DAI compiled and
loaded, so that the kernel audio subsystem has a complete I2S interface to the codec.

**EARS Requirements**
1. [Ubiquitous] The kernel config shall enable `CONFIG_SND_SOC_ES8316` (ES8388 family).
2. [Ubiquitous] The kernel config shall enable the Primary MI2S DAI for QCS6490 LPASS.
3. [Event-driven] When the kernel boots, `cat /proc/asound/pcm` shall list
   `MI2S-LPAIF-RX-PRIMARY es8328-hifi-analog-3` as hw:0,3 (playback) and
   `MI2S-LPAIF-TX-PRIMARY es8328-hifi-analog-2` as hw:0,2 (capture).

**Acceptance Criteria**
- [x] `dmesg | grep -i es8388` shows no `probe failed` errors.
- [x] `cat /proc/asound/pcm` lists hw:0,2 (capture) and hw:0,3 (playback) for ES8388/MI2S.
- [x] `i2cdump -y 11 0x11` returns live register reads.

---

### REQ-002: Device Tree — I2C and MI2S DAI link ✅ DONE

**User Story**
As a BSP developer, I want the ES8388 I2C node and Primary MI2S DAI link declared in the
Device Tree, so that the ALSA sound card is registered at boot.

**EARS Requirements**
1. [Ubiquitous] The DT shall declare an ES8388 node on i2c11 at address 0x11.
2. [Ubiquitous] The DT shall declare a `sound` node with `qcom,pri-mi2s-rx` / `qcom,pri-mi2s-tx`
   CPU DAIs paired to the ES8388 codec DAI.
3. [Ubiquitous] GPIO_96–100 pinctrl active state: drive-strength 8 mA, bias-disable.

**Acceptance Criteria**
- [x] `i2cdetect -y 11` shows a device at 0x11.
- [x] `aplay -l` lists a PCM attributed to ES8388/MI2S-LPAIF-RX-PRIMARY.

---

### REQ-003: PAL — fix PAL_FATAL in SessionAlsaUtils

**User Story**
As a BSP developer, I want PAL to log and recover from missing ALSA mixer controls instead
of calling `abort()`, so that PAL can operate on backends that AGM has not yet registered.

**Background**
`session/src/SessionAlsaUtils.cpp` in our current SRCREV (`3e5cf712`) has two `PAL_FATAL`
macro calls (lines 351 and 586) for missing ALSA mixer controls. `PAL_FATAL` calls `abort()`,
causing SIGABRT in PipeWire. Qualcomm's `audio-platform-arintf.*` branches changed both to
`PAL_ERR` (commit `5cfdb4a9`, Apr 2026), and the same fix is visible in the non-`r1-rel`
development tree for `session/src/`. This is a defensive fix, not a functional change: PAL
returns `-EINVAL` instead of crashing, allowing higher layers to handle the error.

**EARS Requirements**
1. [Ubiquitous] The `qcom-pal_git.bbappend` shall apply a sed patch changing `PAL_FATAL` to
   `PAL_ERR` for both mixer control failure paths in `session/src/SessionAlsaUtils.cpp`.
2. [If] If PAL cannot find an ALSA mixer control during stream setup, then PAL shall log the
   error and return `-EINVAL` rather than calling `abort()`.

**Acceptance Criteria**
- [ ] After the patch, `grep PAL_FATAL session/src/SessionAlsaUtils.cpp` in the PAL source
  tree returns no results for the `invalid mixer control` cases.
- [ ] Opening `pal_sink_headset_db` no longer causes SIGABRT in `journalctl -u pipewire`.

**Implementation note**
```bash
# In qcom-pal_git.bbappend do_install:append or do_configure:prepend:
sed -i 's/PAL_FATAL(LOG_TAG, "invalid mixer control:/PAL_ERR(LOG_TAG, "invalid mixer control:/g' \
    "${S}/session/src/SessionAlsaUtils.cpp"
```

**Priority**: Must

---

### REQ-004: PAL XML config — map headphone to SPEAKER_I2S / MI2S PRIMARY

**User Story**
As a BSP developer, I want `PAL_DEVICE_OUT_WIRED_HEADPHONE` to select a GKV with no ACDB
entry and backend MI2S-LPAIF-RX-PRIMARY, so that PAL proceeds past the metadata push stage
and opens the ES8388 PCM device without requiring QACT-generated ACDB changes.

**Background**
PAL's ACDB metadata push (`SessionAlsaUtils.cpp:570–590`) is guarded by
`if (streamDeviceKV.size() > 0)`. If the GKV used for the device has **no entry in the ACDB
binary**, `streamDeviceKV` is empty and the entire metadata push (including `getBeMixerControl`)
is skipped. `SPEAKER_I2S (0xA200000E)` is defined in `kvh2xml.h` but has no corresponding
graph in the `qcs6490_rb3gen2` ACDB binary — making it ideal as a QACT-free passthrough GKV.

The downstream backend binding (`MI2S-LPAIF-RX-PRIMARY`) is set in `resourcemanager.xml`
and is independent of the ACDB graph content.

**EARS Requirements**
1. [Ubiquitous] `qcom-pal_git.bbappend` shall patch `usecaseKvManager.xml` to set
   `PAL_DEVICE_OUT_WIRED_HEADPHONE` GKV to key `0xA2000000` value `0xA200000E` (SPEAKER_I2S).
2. [Ubiquitous] `qcom-pal_git.bbappend` shall patch `resourcemanager_QCS6490_RB3Gen2.xml` to
   set `PAL_DEVICE_OUT_WIRED_HEADPHONE` `<back_end_name>` to `MI2S-LPAIF-RX-PRIMARY`.
3. [Event-driven] When PAL opens a headphone stream, it shall NOT call `getBeMixerControl`
   for the MI2S PRIMARY backend (because `streamDeviceKV.size() == 0`).

**Acceptance Criteria**
- [ ] PAL log shows `streamDeviceKV size: 0` (or equivalent) for the headphone device path.
- [ ] `journalctl -u pipewire` shows no `invalid mixer control` entries during headphone open.

**Priority**: Must

---

### REQ-005: AGM enablement — full AudioReach userspace stack

**User Story**
As a BSP developer, I want the AGM service (`qcom-agm`) running and PAL compiled in AGM mode,
so that the full AudioReach stack is operational and ALSA mixer controls for all registered
backends are visible.

**Background**
The current build compiles PAL with `--enable-upstream-support=yes`, a non-standard mode that
bypasses AGM. The correct AudioReach architecture routes PAL → AGM → ARGS → ADSP. AGM creates
`"<backend> metadata"` ALSA mixer controls through its mixer plugin; without AGM, those controls
are absent and any non-empty ACDB metadata push crashes (or, after REQ-003 patch, fails silently).

REQ-003 and REQ-004 are a targeted workaround to unblock playback testing. REQ-005 is the
architecturally complete solution that should supersede both once validated.

**EARS Requirements**
1. [Ubiquitous] The `qcom-pal_git.bbappend` shall NOT set `--enable-upstream-support=yes`
   (AGM mode is the default).
2. [Event-driven] When the system boots, `amixer controls | grep metadata` shall list at least
   one `<backend> metadata` control per active PCM backend registered with AGM.
3. [Ubiquitous] The AGM card-defs XML shall include a PCM device entry for the ES8388 MI2S path
   so that PAL can open streams through it.
4. [If] If PAL opens `pal_sink_headset_db`, then PAL shall successfully push ACDB metadata via
   the AGM mixer controls without returning an error.

**Acceptance Criteria**
- [ ] `ps aux | grep agm` (or equivalent systemd unit check) shows AGM service running.
- [ ] `amixer controls | grep "MI2S-LPAIF-RX-PRIMARY metadata"` returns a result.
- [ ] `pw-cat -p --target pal_sink_headset_db test.wav` completes without crash.

**Open Questions**
- Is `qcom-agm` already an `RDEPENDS` of `qcom-pal` in `meta-qcom-hwe`, or must it be
  explicitly added to `qcom-multimedia-image` in `meta-local`?
- Does the AGM `card-defs.xml` for QCS6490 RB3Gen2 already include an MI2S PRIMARY entry,
  or must a custom entry be added?
- Does removing `--enable-upstream-support=yes` require any other PAL configure flags?

**Priority**: Should (supersedes REQ-003 + REQ-004 once working)

---

### REQ-006: Playback functional test — LINE OUT (CN6)

**User Story**
As a developer, I want to play a WAV file through the LINE OUT jack (CN6), so that I can
confirm the complete TX path: LPASS DMA → MI2S-LPAIF-RX-PRIMARY → ES8388 DAC → LOUT2/ROUT2.

**EARS Requirements**
1. [Event-driven] When `pw-play` (or `pw-cat -p`) plays a 1 kHz 16-bit 48 kHz stereo WAV
   targeting `pal_sink_headset_db`, the ES8388 shall output audible audio on LOUT2/ROUT2 within
   2 seconds of command start.
2. [Ubiquitous] ES8388 mixer control `"Output 2 Playback Volume"` (Left and Right) shall be set
   ≥ 30/63 before playback; the default after boot is 0/63 (muted).
3. [If] If PipeWire is used, then PipeWire shall not crash and shall not emit `SIGABRT` entries
   in the journal when `pal_sink_headset_db` is opened.

**Acceptance Criteria**
- [ ] CN6 connected to amplifier or oscilloscope; `pw-play test.wav` produces audible / visible
  1 kHz sine on both channels.
- [ ] `journalctl -u pipewire` during playback: no `PAL_FATAL`, no `SIGABRT`.
- [ ] `dmesg` during playback: no LPASS underrun or xrun errors.

**Note**: LOUT2/ROUT2 (CN6 centre pins) is the primary target — it is always-connected via ES8388
DAPM NULL routes (Left DAC → Left Mixer → Left Out 2 → LOUT2). LOUT1/ROUT1 requires an
additional mixer switch to be enabled.

**Priority**: Must

---

### REQ-007: Capture functional test — MIC IN

**User Story**
As a developer, I want to record from MIC IN, so that I can confirm the RX path:
MIC1_L/R → ES8388 ADC → MI2S-LPAIF-TX-PRIMARY → LPASS DMA.

**EARS Requirements**
1. [Event-driven] When `pw-record` (or `arecord`) captures for 5 seconds, the result WAV shall
   contain non-silent audio when a sound source is present at MIC IN.
2. [Ubiquitous] ES8388 ADC capture path (`Input Mux 1`, `ALC Capture Volume`) shall be
   configured in the ALSA mixer state before recording.
3. [If] If no microphone is connected, the captured file shall be a valid (silent) WAV.

**Acceptance Criteria**
- [ ] 5-second recording with microphone: WAV is non-silent and audible on playback.
- [ ] `dmesg` during capture: no LPASS overrun or xrun errors.

**Priority**: Must

---

### REQ-008: PipeWire integration

**User Story**
As a developer, I want PipeWire to enumerate the ES8388 as a sink and source via the PAL
plugin, so that standard Linux audio applications use the codec without raw ALSA access.

**EARS Requirements**
1. [Event-driven] When PipeWire starts, it shall enumerate `pal_sink_headset_db` as a playback
   sink node and the ES8388 capture device as a source node.
2. [Where AGM is enabled] PipeWire shall use the PAL plugin backend for ES8388 (not raw ALSA).
3. [Ubiquitous] `pw-cli list-objects` shall list at least one sink and one source for ES8388.

**Acceptance Criteria**
- [ ] `pw-cli list-objects | grep pal_sink_headset_db` returns the sink node.
- [ ] `pw-cat -p --target pal_sink_headset_db test.wav` plays audio and PipeWire survives.

**Note**: PipeWire runs as uid 989 (`pipewire` user). Test commands require
`PIPEWIRE_RUNTIME_DIR=/run/pipewire` and `su -s /bin/sh pipewire -c '...'`.

**Priority**: Must
