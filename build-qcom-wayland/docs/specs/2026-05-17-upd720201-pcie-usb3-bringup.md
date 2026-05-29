# uPD720201 PCIe-to-USB3 Type-A Bring-Up

**Date:** 2026-05-17
**Board:** AR6490QC01 Rev 0.1
**Platform:** QCS6490 RB3 Gen2 Vision Kit — Yocto/BitBake (`qcom-wayland`)

---

## Hardware Context

| Item | Detail |
|------|--------|
| Hub IC | Renesas μPD720201K8-701-BAC-A (U1201), QFN-68 |
| Upstream connection | QCS6490 SoM PCIe1 x1 (5 GT/s Gen2, 85Ω differential) |
| PCIe reset | `PCIE1_RESET_N` / `PERST1B` via GPIO_2 (active low) |
| PCIe wake | `PCIE1_WAKE_N` via GPIO_3 |
| PCIe clock request | `PCIE1_CLK_REQ_N` via GPIO_79 |
| Hub hardware reset | `UPD_HUB_RST` via GPIO_162, active low, level-shifted (VNEG_GPIO_1P8 → PCIE0_3.3V) |
| Reference clock | Y1 24 MHz crystal, 16 pF, 30 ppm |
| Core voltage | 1.05V from on-board SY8003DFC buck (from 3.3V) |
| I/O voltage | PCIE0_3.3V / PCIE0_A3.3V |
| Downstream port mapping | |
| — Port(LAN1) | AX88179B → LAN1 RJ45 (excluded from this spec) |
| — Port(LAN2) | AX88179B → LAN2 RJ45 (excluded from this spec) |
| — Port(TYPE-A 1) | USB3.0 Type-A HOST1 connector (RUP-ZZ-00Q2_p), signals UPD_USB1_SS_* |
| — Port(TYPE-A 2) | USB3.0 Type-A HOST2 connector (RUP-ZZ-00Q2_p via CN13A), signals UPD_USB2_SS_* |
| HOST1 VBUS | VCCV5_USB30_HOST1 from SYS280AAC U14 (max 1300mA); EN pulled high via R120/R121 — always-on from VCC5V |
| HOST2 VBUS | VCCV5_USB30_HOST2 from SYS280AAC U13 (max 1300mA); EN pulled high via R117/R118 — always-on from VCC5V |
| Linux driver | `xhci-pci` (standard kernel, auto-binds on PCIe enumeration) |
| LAN ports (out of scope) | AX88179B USB Ethernet on Port(LAN1) and Port(LAN2) — not part of this bring-up |

### Observed Boot Behaviour (Current Image, Pre-Fix)

From live board dmesg (`lspci` / `dmesg` / `modprobe` test, 2026-05-17):

| Observation | Detail |
|-------------|--------|
| PCIe1 link | Up — uPD720201 detected at `0001:01:00.0` |
| GPIO_162 hub reset | Already deasserted by existing DTS — no action needed |
| Firmware load | `failed to load firmware renesas_usb_fw.mem, fallback to ROM` |
| Firmware path | `/lib/firmware/renesas_usb_fw.mem` → dangling symlink → `/var/usbfw/renesas_usb_fw.mem` (file absent) |
| ROM fallback result | `can't setup: -110` (ETIMEDOUT) — uPD720201 rev 03 **cannot run on ROM alone** |
| xHCI probe | Fails every time until firmware file is present |
| QPS615 probe | `I2c write failed ret -110` — not present on AR6490QC01, generates noise but does not block PCIe |

### Base DTS State (Before AR6490QC01 Changes)

| Node | Status in base DTS | Notes |
|------|--------------------|-------|
| `pcie1` | `okay` (`qcs6490-rb3gen2.dts`) | Already enabled with GPIO_2 PERST#, GPIO_79 CLK_REQ |
| `pcie1_phy` | `okay` (`qcs6490-rb3gen2.dts`) | Correct power supplies already set |
| `pcie1` (addons overlay) | QPS615 switch topology | `qcs6490-addons-rb3gen2.dtsi` adds QPS615 PCIe-Ethernet endpoints — must be suppressed for AR6490QC01 |
| `usbhub_rest_vreg` | Defined in addons DTS | `gpio = <&tlmm 162 GPIO_ACTIVE_LOW>`, already working |
| `pcie1_usb_hub_reset_default` | Defined in addons DTS | `pins = "gpio162"`, `output-high` default, already applied |

---

## Requirements

### REQ-01: PCIe1 QPS615 Topology Override

**User Story**
As a BSP engineer, I want the QPS615 PCIe switch entries from `qcs6490-addons-rb3gen2.dtsi` suppressed in the AR6490QC01 device tree, so that the kernel does not attempt to probe QPS615 hardware that does not exist on this board.

**EARS Requirements**
1. [Ubiquitous] The AR6490QC01 addons DTS shall delete or override the `pcieport0` child node and QPS615 sub-nodes added by `qcs6490-addons-rb3gen2.dtsi` under `&pcie1`.
2. [Ubiquitous] The `dummy-supply = <&qps615_switch>` reference in `&pcie1` shall be removed for AR6490QC01.
3. [If] If QPS615 probe entries are not removed, then the kernel shall emit probe errors for missing QPS615 hardware and may block PCIe1 enumeration.

**Acceptance Criteria**
- [ ] Given a booted system, when `dmesg | grep -i qps615` is checked, then no probe or timeout errors appear.
- [ ] Given a booted system, when `lspci` is run, then only the uPD720201 (PCI ID `1912:0014`) appears on PCIe1 — no QPS615 entries.

**Priority:** Must

---

### REQ-02: uPD720201 xHCI Host Controller Recognition

**User Story**
As a BSP engineer, I want the uPD720201 recognized as an xHCI host controller by the Linux kernel, so that USB3 devices attached to its downstream ports can be used.

**EARS Requirements**
1. [Event-driven] When the system boots and PCIe1 link training completes, the kernel shall bind the `xhci_pci` driver to the uPD720201 (PCI ID `1912:0014`).
2. [Ubiquitous] The xHCI controller shall expose USB3 SuperSpeed (5 Gbps) and USB2 High-Speed root hub ports to the Linux USB subsystem.
3. [Ubiquitous] The `renesas_usb_fw.mem` firmware file shall be present at `/lib/firmware/renesas_usb_fw.mem` (not as a dangling symlink) when the kernel probes the uPD720201.
4. [If] If PCIe link training fails within the kernel's default timeout, then the kernel shall log a link-down error and the uPD720201 shall not appear in `lspci`.

**Acceptance Criteria**
- [ ] Given a booted system, when `lspci` is run, then a Renesas USB 3.0 host controller (`1912:0014`) appears on PCIe1.
- [ ] Given a booted system, when `lsusb -t` is run, then a SuperSpeed root hub entry appears corresponding to the uPD720201 xHCI instance.
- [ ] Given the xHCI controller is active, when `dmesg | grep -i xhci` is inspected, then no probe errors appear.
- [ ] Given PCIe1 is up, when `dmesg | grep pcie1` is checked, then a link-up message at Gen2 x1 speed is present.

**Note:** Firmware is mandatory. The uPD720201 rev 03 on this board requires `renesas_usb_fw.mem` — ROM fallback (`-110` ETIMEDOUT) confirmed non-functional on live board test.

**Priority:** Must

---

### REQ-03: USB3 Type-A VBUS Power Availability

**User Story**
As a BSP engineer, I want to confirm that VCCV5_USB30_HOST1 and VCCV5_USB30_HOST2 are available at boot without GPIO intervention, so that USB devices plugged into the Type-A connectors receive 5V power.

**EARS Requirements**
1. [Ubiquitous] `VCCV5_USB30_HOST1` shall be active whenever `VCC5V` is present (SYS280AAC U14 EN is pulled high via R120/R121 with no GPIO gate).
2. [Ubiquitous] `VCCV5_USB30_HOST2` shall be active whenever `VCC5V` is present (SYS280AAC U13 EN is pulled high via R117/R118 with no GPIO gate).
3. [Ubiquitous] No `regulator-fixed` DTS node with GPIO control is required for HOST1 or HOST2 VBUS.

**Acceptance Criteria**
- [ ] Given a powered board with VCC5V present, when 5V is measured at the HOST1 Type-A VBUS pin, then it reads 4.75–5.25V.
- [ ] Given a powered board with VCC5V present, when 5V is measured at the HOST2 Type-A VBUS pin, then it reads 4.75–5.25V.
- [ ] Given a USB device is connected to HOST1 or HOST2, when `lsusb` is run, then the device enumerates without VBUS power errors in `dmesg`.

**Priority:** Must (verification only — no DTS work required)

---

### REQ-04: uPD720201 Hub Hardware Reset Deassertion

**User Story**
As a BSP engineer, I want `GPIO_162` (`UPD_HUB_RST`, active low) deasserted at boot so that the uPD720201 exits reset and is reachable on the PCIe bus.

**EARS Requirements**
1. [Ubiquitous] `GPIO_162` shall be configured as output in the device tree, default high (reset deasserted), using the `pcie1_usb_hub_reset_default` pinctrl state already defined in `qcs6490-addons-rb3gen2.dtsi`.
2. [Event-driven] When the board powers on, `GPIO_162` shall be driven high before PCIe1 link training begins, releasing the uPD720201 from hardware reset.
3. [If] If `GPIO_162` remains asserted low, then the uPD720201 shall not respond on PCIe and `lspci` shall show no device at the PCIe1 endpoint address.

**Acceptance Criteria**
- [ ] Given a booted system, when `gpioget gpiochip0 162` is run, then the value is 1 (high = reset released).
- [ ] Given `GPIO_162` is high, when `lspci` is run, then the uPD720201 appears on the PCIe1 bus.

**Note:** The `pcie1_usb_hub_reset_default` pinctrl (`output-high`, GPIO_162) is already defined in `qcs6490-addons-rb3gen2.dtsi`. The AR6490QC01 addons DTS must ensure this pinctrl is applied (i.e., it is referenced via a DTS node that is probed at boot).

**Priority:** Must

---

### REQ-05: USB3 Device Enumeration on Type-A Ports

**User Story**
As a product engineer, I want USB3 SuperSpeed devices connected to HOST1 or HOST2 to enumerate and be operational, so that the Type-A ports are validated as functional.

**EARS Requirements**
1. [Event-driven] When a USB3 SuperSpeed device is connected to HOST1, the system shall enumerate it at SuperSpeed (5 Gbps) within 3 seconds.
2. [Event-driven] When a USB3 SuperSpeed device is connected to HOST2, the system shall enumerate it at SuperSpeed (5 Gbps) within 3 seconds.
3. [Event-driven] When a USB2 High-Speed device is connected to HOST1 or HOST2, the system shall enumerate it at High-Speed (480 Mbps).
4. [Event-driven] When a USB device is disconnected from HOST1 or HOST2, the kernel shall cleanly remove the device node without errors in `dmesg`.

**Acceptance Criteria**
- [ ] Given a USB3 flash drive inserted in HOST1, when `lsusb -t` is run, then it appears as a SuperSpeed device under the uPD720201 xHCI host.
- [ ] Given a USB3 flash drive inserted in HOST2, when `lsusb -t` is run, then it appears as a SuperSpeed device under the uPD720201 xHCI host.
- [ ] Given a USB mass storage device on HOST1, when `ls /dev/sd*` is run, then a new block device appears.
- [ ] Given the device is then unplugged, when `dmesg` is checked, then a clean disconnect message appears with no errors.

**Priority:** Must

---

## Open Questions

All open questions resolved from live board test (2026-05-17).

| # | Question | Resolution |
|---|----------|------------|
| OQ-1 | GPIO number for `UPD_HUB_RST` | **GPIO_162** — confirmed working; uPD720201 already detected on PCIe |
| OQ-2 | Does uPD720201 require Renesas firmware blob? | **Yes, mandatory.** `/lib/firmware/renesas_usb_fw.mem` is a dangling symlink; ROM fallback fails with `-110` |
| OQ-3 | QPS615 probe errors? | **Yes, probe fails** (`I2C write failed, ret -110`) — generates log noise, does not block PCIe enumeration |

---

## Implementation Scope

The following work is required (not part of this spec — see implementation plan):

### Priority 1 — Firmware (blocks everything)
- Provide `renesas_usb_fw.mem` as a real file at `/lib/firmware/renesas_usb_fw.mem` in the Yocto image (via `linux-firmware` package or a custom firmware recipe). The existing dangling symlink must be replaced or the target populated.

### Priority 2 — DTS cleanup (log noise only)
- Create `qcs6490-addons-ar6490qc01-usb3hub.dtsi` in `meta-local` to suppress the QPS615 topology inherited from `qcs6490-addons-rb3gen2.dtsi` (delete `pcieport0` node, remove `dummy-supply` from `&pcie1`).
- Include the new DTSI from `qcs6490-addons-ar6490qc01.dts`.

**No changes needed to:** `pcie1` enable, `pcie1_phy`, GPIO_162 hub reset, HOST1/HOST2 VBUS, or GPIO_2/GPIO_79 pinctrl — all already working in the current image.

All changes go into `meta-local` — no modifications to upstream BSP layers.
