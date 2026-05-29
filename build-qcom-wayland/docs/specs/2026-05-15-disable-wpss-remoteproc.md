# REQ-001: Disable WPSS to eliminate remoteproc crash loop

**User Story**
As a firmware integrator, I want the WPSS remote processor disabled at boot, so that
the repeated `qcom_q6v5_pas: fatal error without message` crash/recovery cycle is
eliminated from the boot log and system resources are not wasted restarting a
subsystem that is not needed.

---

## Background

On the `qcs6490-rb3gen2-vision-kit` target, the WPSS (Wireless Processor SubSystem,
device-tree node `8a00000.remoteproc`) crashes on every boot and is restarted by the
`qcom_q6v5_pas` remoteproc driver every ~10 seconds. Crash counter reaches 700+
within an hour of uptime. Root cause: WiFi BDF / firmware is absent or invalid, and
WiFi is not a required feature for this build.

Observed log pattern (repeating):
```
qcom_q6v5_pas 8a00000.remoteproc: fatal error without message
remoteproc remoteproc1: crash detected in 8a00000.remoteproc: type fatal error
remoteproc remoteproc1: handling crash #NNN in 8a00000.remoteproc
remoteproc remoteproc1: recovering 8a00000.remoteproc
remoteproc remoteproc1: remote processor 8a00000.remoteproc is now up
```

---

## EARS Requirements

1. **[Ubiquitous]** The `qcs6490-rb3gen2-vision-kit` build shall not load or start
   the WPSS firmware at boot.

2. **[Ubiquitous]** The `qcom_q6v5_pas` driver shall not attempt to recover the WPSS
   after a crash on the `qcs6490-rb3gen2-vision-kit` target.

3. **[Unwanted behaviour]** If the `ath11k` WiFi driver attempts to initialise, then
   the kernel shall not load it on the `qcs6490-rb3gen2-vision-kit` target.

4. **[Event-driven]** When the system boots, the `remoteproc remoteproc1` crash/recovery
   log cycle shall not appear.

5. **[Ubiquitous]** All other remote processors (ADSP, CDSP, MPSS) shall continue to
   operate normally; only the WPSS shall be disabled.

---

## Acceptance Criteria

- [ ] Given a fresh boot, when `dmesg | grep -i 'wpss\|remoteproc.*fatal\|8a00000'`
      is run, then no fatal/crash lines appear.
- [ ] Given a system running for 60 seconds, when `dmesg | grep "handling crash"` is
      run, then the output is empty (no WPSS crash counter increments).
- [ ] Given the build is flashed, when `dmesg | grep ath11k` is run, then no
      `qmi failed` or `failed to download BDF` lines appear.
- [ ] All other remoteproc subsystems start and operate without regression.

---

## Implementation Approach (for writing-plans)

Preferred Yocto approach (in priority order):

1. **Device tree overlay** — add a `.dts` overlay or `bbappend` that sets
   `status = "disabled"` on the `remoteproc@8a00000` (WPSS) DT node. This prevents
   `qcom_q6v5_pas` from registering the device at all.

2. **Kernel config fragment** — add a `.cfg` fragment to the `linux-qcom-downstream`
   (or equivalent) recipe that removes `CONFIG_QCOM_Q6V5_WPSS=y` and optionally
   `CONFIG_ATH11K`.

3. **Module blacklist** — as a last resort, install a `modprobe.d` conf file to
   blacklist `ath11k_ahb` and `ath11k` if they are built as modules.

Approach 1 is preferred because it prevents the WPSS from being registered at the
platform layer, removing the root of the crash loop regardless of driver config.

---

**Priority**: Must
