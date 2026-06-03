FILESEXTRAPATHS:prepend := "${THISDIR}/qcom-agm:"

SRC_URI:append = " file://0001-fix-i2s-sd-line-idx-for-es8388-primary-mi2s.patch;patchdir=${S}"
