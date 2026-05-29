# GL852G USB2 Hub Bring-Up

**Date:** 2026-05-15
**Board:** AR6490QC01 Rev 0.1
**Platform:** QCS6490 RB3 Gen2 Vision Kit — Yocto/BitBake (`qcom-wayland`)

---

## Hardware Context

| Item | Detail |
|------|--------|
| Hub IC | GL852G-DHG12 (U23), QFN-28, 1 upstream + 4 downstream ports, MTT |
| Upstream connection | SoM `USB1_HS_DP/DM` → JP1 → R174/R175 (0Ω) → GL852G DM0/DP0 |
| JP1 | HDR2X2_2MM pad-shared jumper; must be set to hub position (not Micro USB OTG) |
| 5V power | APL3556 3A LDO; EN driven by `GPIO_36` via F75909M level shifter (1.8V→3.3V) |
| Hub reset | GL852G RESET# driven by `GPIO_37` via F75909M (active low) |
| USB controller | `usb_2` — HS-only DWC3 at `0x08CF8800` (sc7280 SoC base) |
| Current DTS state | `usb_2` disabled; `usb_2_dwc3` child deleted by `/delete-node/` in `qcs6490-rb3gen2.dts` |
| Downstream ports | USB-E1, USB-E2 (Type-A external); J10 (internal header 1×5 2mm); USB-E4 (LVDS touch) |

---

## Requirements

### REQ-01: USB2 HS Controller in Host Mode

**User Story**
As a BSP engineer, I want the QCS6490 USB2 HS controller (`usb_2`) enabled in host mode, so that the SoM can act as USB host on the `USB1_HS` bus that feeds the GL852G upstream port.

**EARS Requirements**
1. [Ubiquitous] The `usb_2` DWC3 controller shall be enabled in the device tree with `dr_mode = "host"`.
2. [Ubiquitous] The `usb_2_hsphy` shall be enabled with the correct VDDA supply regulators (`vreg_l10c_0p88`, `vreg_l2b_3p072`, `vreg_l1c_1p8`).
3. [Ubiquitous] The `usb_2_dwc3` child node, previously deleted in `qcs6490-rb3gen2.dts`, shall be restored in the AR6490QC01 addons device tree.

**Acceptance Criteria**
- [ ] Given a booted system, when `lsusb -t` is run, then a HS host controller entry appears for the second DWC3 instance.
- [ ] Given the controller is probed, when `dmesg` is inspected, then no `usb_2` probe errors appear.

**Priority:** Must

---

### REQ-02: Hub 5V Power Enable via GPIO_36

**User Story**
As a BSP engineer, I want `GPIO_36` to assert on boot and enable the APL3556 LDO that powers the GL852G 5V rail (`USB20_5V`), so that the hub has power before the USB controller begins enumeration.

**EARS Requirements**
1. [Ubiquitous] A `regulator-fixed` node shall model the `USB20_5V` rail, controlled by `GPIO_36` (active high, VREG_GPIO_1P8 domain, tlmm GPIO bank).
2. [Event-driven] When the `usb_2` controller is probed, the `USB20_5V` regulator shall be enabled.
3. [State-driven] While `USB20_5V` is disabled, the APL3556 output shall be off and no 5V power shall reach the GL852G.

**Acceptance Criteria**
- [ ] Given a booted system, when GPIO_36 state is read via `/sys/class/gpio` or `gpiod`, then it is asserted (high).
- [ ] Given the regulator is enabled, when the APL3556 output is probed with a multimeter, then it reads ~5V on the `USB20_5V` net.

**Priority:** Must

---

### REQ-03: Hub Reset Deassertion via GPIO_37

**User Story**
As a BSP engineer, I want `GPIO_37` to deassert the GL852G RESET# line after power is stable, so that the hub exits reset and begins operating before the USB controller starts device enumeration.

**EARS Requirements**
1. [Ubiquitous] `GPIO_37` shall be configured as an output in the device tree, active low, mapped to the GL852G hub `reset-gpios` property.
2. [Event-driven] When the `USB20_5V` regulator is enabled, `GPIO_37` shall deassert (drive high) to release the hub from reset.
3. [If] If `USB20_5V` is not yet stable, then `GPIO_37` shall remain asserted (drive low) to hold the hub in reset.

**Acceptance Criteria**
- [ ] Given a booted system, when GPIO_37 state is read, then it is deasserted (high = reset released).
- [ ] Given reset is released, when `dmesg` is inspected, then no GL852G reset timeout or hub init failure is reported.

**Priority:** Must

---

### REQ-04: GL852G Hub Enumeration

**User Story**
As a BSP engineer, I want the GL852G to enumerate on the USB2 bus as a 4-port hub, so that downstream USB devices can be connected and used.

**EARS Requirements**
1. [Event-driven] When `usb_2` host is active, `USB20_5V` is enabled, and RESET# is deasserted, the GL852G shall enumerate as a USB2.0 hub (Genesys Logic VID `0x05e3`).
2. [Ubiquitous] The hub shall expose 4 downstream logical ports to the Linux USB subsystem.
3. [If] If the hub fails to enumerate within 5 seconds of reset deassertion, then the kernel shall log an error and the hub device shall not appear in `lsusb`.

**Acceptance Criteria**
- [ ] Given a booted system, when `lsusb` is run, then a Genesys Logic hub device (`05e3:xxxx`) appears.
- [ ] Given the hub is enumerated, when `lsusb -t` is run, then 4 downstream ports are shown under the hub node.

**Priority:** Must

---

### REQ-05: Downstream Port Functionality

**User Story**
As a product engineer, I want USB devices plugged into the two Type-A external ports (USB-E1, USB-E2) to be detected and functional, so that end-user peripherals work.

**EARS Requirements**
1. [Event-driven] When a USB device is connected to USB-E1 or USB-E2, the system shall enumerate it within 2 seconds.
2. [Event-driven] When a USB mass storage device is connected to USB-E1 or USB-E2, the system shall mount it and make it accessible under `/dev/sd*`.
3. [Event-driven] When a USB device is disconnected, the kernel shall cleanly remove the device node without errors.

**Acceptance Criteria**
- [ ] Given USB-E1 has a USB flash drive inserted, when `lsusb` is run, then the flash drive appears as a child of the GL852G hub.
- [ ] Given the flash drive is detected, when `ls /dev/sd*` is run, then a new block device appears.
- [ ] Given the device is then unplugged, when `dmesg` is checked, then a clean disconnect message appears with no errors.

**Priority:** Must

---

### REQ-06: JP1 Hardware Prerequisite

**User Story**
As a bring-up engineer, I want JP1 verified to be in hub position before running any software test, so that a hardware misconfiguration is not mistaken for a software bug.

**EARS Requirements**
1. [Ubiquitous] JP1 (HDR2X2_2MM) shall bridge `USB1_HS_DP` to `USB20_HUB_DP` and `USB1_HS_DM` to `USB20_HUB_DM`.
2. [If] If JP1 is set to the Micro USB position, then the GL852G upstream port shall receive no USB signal and the hub shall not enumerate regardless of software state.

**Acceptance Criteria**
- [ ] Given JP1 shunts are installed, when the hub enumerates successfully (REQ-04 passes), then JP1 is confirmed in hub position.
- [ ] Given JP1 orientation is uncertain, when the Micro USB OTG port is tested instead, then if OTG enumerates but the hub does not, JP1 must be rotated 90°.

**Priority:** Must (hardware gate — must pass before software tests are meaningful)

---

## Open Questions

- **Q1:** What is the exact GL852G PID (Product ID) on this board? Needed to write a precise `compatible` string in the hub DTS node. Can be read from `lsusb` after first enumeration.
- **Q2:** Should the LVDS Touch port (USB-E4, downstream port 4) be tested as part of this bring-up, or deferred to the touch panel bring-up task?
- **Q3:** Is there a boot-time ordering constraint between `USB20_5V` enable and any other regulator sequence (e.g., does APL3556 require a specific input voltage settling time)?

---

## Implementation Scope

The following DTS work is required (not part of this spec — see implementation plan):

1. Add `usb_hub_vbus` `regulator-fixed` node (GPIO_36, tlmm, active-high)
2. Restore `usb_2_dwc3` child node with `dr_mode = "host"`; enable `usb_2` and `usb_2_hsphy`
3. Add hub node under `usb_2_dwc3` with `reset-gpios = <&tlmm 37 GPIO_ACTIVE_LOW>`
4. Add pinctrl entries for GPIO_36 and GPIO_37 as outputs

All changes go into a new `qcs6490-addons-ar6490qc01-usb2hub.dtsi` or appended to the existing AR6490QC01 addons DTS, not to the upstream `qcs6490-rb3gen2.dts`.
