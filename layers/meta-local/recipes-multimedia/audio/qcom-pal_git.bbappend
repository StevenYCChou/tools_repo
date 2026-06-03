# Remap PAL_DEVICE_OUT_WIRED_HEADPHONE GKV from Codec DMA (SoundWire, 0xA2000001/0xA2000002)
# to I2S PRIMARY (0xA2000010) for ES8388 via MI2S0.
#
# usecaseKvManager.xml is the generic config (from qcm6490/) loaded by PAL at runtime.
# Two substitutions are needed:
#   1. <device> block  : DEVICERX 0xA2000001 → 0xA2000010
#   2. <devicepp> DEEP_BUFFER block: DEVICERX 0xA2000002 → 0xA2000010

do_install:append() {
    KV="${D}${sysconfdir}/usecaseKvManager.xml"

    # Fix 1: device block for wired headphone — change 0xA2000001 to 0xA2000010
    # The device block has comment "DEVICERX - HEADPHONES" immediately before the kv entry.
    # Speaker uses the same value but its comment says "DEVICERX - SPEAKER", so this is safe.
    sed -i '/<!-- DEVICERX - HEADPHONES -->/{n;s/value="0xA2000001"/value="0xA2000010"/;}' "${KV}"

    # Fix 2: devicepp DEEP_BUFFER block for wired headphone — change 0xA2000002 to 0xA2000010
    # 0xA2000002 only appears in headphone devicepp entries (no speaker uses it),
    # and VOIP_RX/VOICE_CALL entries also use 0xA2000002 — leave those as-is.
    # Target only the DEEP_BUFFER StreamType line, then fix the next DEVICERX kv.
    sed -i '/StreamType="PAL_STREAM_DEEP_BUFFER/{n;/<!-- DEVICERX/{n;s/value="0xA2000002"/value="0xA2000010"/;}}' "${KV}"
}
