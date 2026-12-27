# Allwinner Cortex-A55 octa core 2/4GB RAM SoC USB3 USB-C 2x GbE LCD
BOARD_NAME="Avaota A1"
BOARD_VENDOR="avaota"
INTRODUCED="2024"
BOARDFAMILY="sun55iw3-vendor"
BOARD_MAINTAINER="chainsx"
KERNEL_TARGET="vendor"
KERNEL_TEST_TARGET="vendor"
BOOT_FDT_FILE="allwinner/sun55i-t527-avaota-a1.dtb"
SERIALCON="ttyAS0"
BOOTCONFIG="sun55iw3_defconfig"
SRC_EXTLINUX="yes"
SRC_CMDLINE="earlycon=uart8250,mmio32,0x02500000 clk_ignore_unused initcall_debug=0 console=ttyAS0,115200 loglevel=8 rootwait cgroup_enable=cpuset cgroup_memory=1 cgroup_enable=memory swapaccount=1 kasan=off init=/sbin/init"

function post_family_config__uboot_config() {
	display_alert "$BOARD" "BSP U-Boot overrides for $BOARD - $BRANCH" "info"
	UBOOT_TARGET_MAP="boot-package-t527;;boot0_sdcard.fex boot_package.fex"
}

function post_family_tweaks__avaota-a1() {
	display_alert "Applying wifi firmware"
	ln -sfn "aic8800/SDIO/aic8800D80" "$SDCARD/lib/firmware/aic8800d80"
	install -d "$SDCARD/etc/modules-load.d"
	printf '%s\n' aic8800_fdrv > "$SDCARD/etc/modules-load.d/avaota-a1-wifi.conf"
	printf '%s\n' lt6911c_mipi vin_v4l2 > "$SDCARD/etc/modules-load.d/avaota-a1-csi.conf"

	local cedar_repo="https://avaotasbc.github.io/avaota-cedar-codec"
	local cedar_key="$SDCARD/usr/share/keyrings/avaota-sun55i-cedar.gpg"
	install -d "$SDCARD/usr/share/keyrings" "$SDCARD/etc/apt/sources.list.d"
	curl --fail --location --proto '=https' --retry 3 --silent --show-error --connect-timeout 15 --max-time 60 \
		"$cedar_repo/KEY.gpg" --output "$cedar_key"
	chmod 0644 "$cedar_key"
	cat > "$SDCARD/etc/apt/sources.list.d/avaota-sun55i-cedar.sources" <<EOF
Types: deb
URIs: $cedar_repo/debian
Suites: ./
Architectures: arm64
Signed-By: /usr/share/keyrings/avaota-sun55i-cedar.gpg
EOF

	# Resolve releases at image assembly time, even when reusing a cached rootfs.
	local fetch="${SRC}/packages/bsp/avaota-a1/fetch-release-deb.sh"
	local -a debs=(/tmp/avaota-a1-monitor.deb)
	local -a services=(avaota-a1-monitor.service)
	"$fetch" avaota-a1-monitor avaota-a1-monitor "$SDCARD/tmp/avaota-a1-monitor.deb"
	if [[ $BOARD == avaota-a1-kvm ]]; then
		"$fetch" avaota-onekvm one-kvm-sun55i "$SDCARD/tmp/one-kvm-sun55i.deb"
		debs+=(/tmp/one-kvm-sun55i.deb)
		services+=(one-kvm.service)
		# One-KVM depends on avaota-cedar-encoder from the newly added source.
		do_with_retries 3 chroot_sdcard_apt_get \
			-o Dir::Etc::sourcelist=/etc/apt/sources.list.d/avaota-sun55i-cedar.sources \
			-o Dir::Etc::sourceparts=- -o APT::Update::Error-Mode=any update
	fi

	# Enable the units for first boot without starting them in the build chroot.
	local -a extra_apt_envs=(SYSTEMD_OFFLINE=1)
	do_with_retries 3 chroot_sdcard_apt_get_install "${debs[@]}"
	chroot_sdcard systemctl --no-reload enable "${services[@]}"
	chroot_sdcard rm -f "${debs[@]}"
}
