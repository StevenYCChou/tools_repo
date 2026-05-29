## [dioptase]

platform: yocto-qcom
project-name: build-qcom-wayland

### Build
build-cmd: cd /home/ycchou/bin/repo_tool && MACHINE=qcs6490-rb3gen2-vision-kit DISTRO=qcom-wayland source setup-environment && bitbake qcom-multimedia-image
flash-cmd: cd /home/ycchou/bin/repo_tool/build-qcom-wayland/tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit && ~/bin/QDL_2.5_Linux_x64/qdl --storage ufs prog_firehose_ddr.elf rawprogram0.xml rawprogram1.xml rawprogram2.xml rawprogram3.xml rawprogram4.xml rawprogram5.xml patch0.xml patch1.xml patch2.xml patch3.xml patch4.xml patch5.xml
flash-transport: usb-qdl
clean-cmd: bitbake qcom-multimedia-image -c cleansstate

### Debug Defaults (overridable at runtime)
uart-port: /dev/ttyUSB0
uart-baud: 115200
uart-login: root
uart-password: oelinux123

### Machine
machine: qcs6490-rb3gen2-vision-kit
distro: qcom-wayland
deploy-dir: tmp-glibc/deploy/images/qcs6490-rb3gen2-vision-kit
