#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Build the release package of each board and put it where the machines
# bring themselves up to date from: a directory they reach as a volume -
# a share mounted here and on them, or what a web server hands out.
#
#   C:Update FROM <volume>:packages/<board> CHECK   (then ... BOOT)
#
#   scripts/publish-packages.sh                   the boards already there
#   scripts/publish-packages.sh qemu_q35 rpi_cm5  the boards named
#   scripts/publish-packages.sh all               every board that has a package
#
# Where they go is this host's own and not in the tree: POWEROS_UPDATES
# names the directory, from the environment or from the settings file
# ${XDG_CONFIG_HOME:-~/.config}/poweros/publish-packages.conf, which the
# script reads as shell first. The environment's goes before the file's,
# and the file's mount command goes with the file's place alone.
#
#   POWEROS_UPDATES=/mnt/updates            packages/<board>/ go under it
#   POWEROS_UPDATES_MOUNT="sudo mount ..."  it is a mount point, and this
#                                           mounts it where it is not
#   POWEROS_UPDATES_VOLUME=UPDATES          the volume the machines read
#                                           it as (UPDATES where unset)
#
# A share the machines reach over the internet wants a sealed connection
# and its own login (C:net/MountShare ... SAVE ENCRYPT on a machine); the
# file that holds the login here is named in POWEROS_UPDATES_MOUNT alone,
# and the settings file is the place for both.
#
# The whole tree is checked first (`./zig build check-all`: the host
# tests, every board's kernel and disk), and every package is built
# before any is copied, so a check or a build that fails publishes
# nothing. release/package-<board>/ is emptied before its build,
# since the build only ever adds files there and a file it has dropped
# would otherwise go up with the rest. Each package then goes over with
# rsync --delete and is checked: the manifest names the board, and the
# place holds as many files and bytes as the package.
#
# The Raspberry Pis' packages carry files this tree does not hold, from
# toolchain/: the CM5's device tree (toolchain/cm5-boot); the CM4's
# device tree and the VideoCore firmware it starts (start4.elf,
# fixup4.dat, toolchain/cm4-boot); the Pi 4B's the same, and the overlay
# that puts the PL011 on the header's pins (overlays/disable-bt.dtbo,
# toolchain/rpi4b-boot) - scripts/fetch-rpi-boot.sh fetches them from
# Raspberry Pi's firmware, and scripts/setup.sh runs it. Without them a
# package lacks them, and C:Update deletes them on the machine, so the
# script refuses such a board.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
settings=${XDG_CONFIG_HOME:-$HOME/.config}/poweros/publish-packages.conf
packaged="visionfive2 qemu_virt rpi_cm5 rpi_cm4 rpi4b qemu_virt_a64 qemu_q35"
cm5_dtb=$root/toolchain/cm5-boot/bcm2712-rpi-cm5-cm5io.dtb
cm4_boot=$root/toolchain/cm4-boot
cm4_files="bcm2711-rpi-cm4.dtb fixup4.dat start4.elf"
pi4b_boot=$root/toolchain/rpi4b-boot
pi4b_files="bcm2711-rpi-4-b.dtb fixup4.dat start4.elf overlays/disable-bt.dtbo"
fetch="scripts/fetch-rpi-boot.sh fetches it"

die() {
	echo "publish-packages: $*" >&2
	exit 1
}

files() { find "$1" -type f | wc -l; }
bytes() { find "$1" -type f -printf '%s\n' | awk '{ s += $1 } END { print s + 0 }'; }

case ${1:-} in
-h | --help)
	sed -n '3,28p' "$0" | sed 's/^# \{0,1\}//'
	exit 0
	;;
esac

# The settings: the file's, then the environment's place over it.
from_environment=${POWEROS_UPDATES:-}
POWEROS_UPDATES=
POWEROS_UPDATES_MOUNT=
POWEROS_UPDATES_VOLUME=UPDATES
if [ -f "$settings" ]; then
	# shellcheck source=/dev/null
	. "$settings"
fi
if [ -n "$from_environment" ] && [ "$from_environment" != "$POWEROS_UPDATES" ]; then
	POWEROS_UPDATES=$from_environment
	POWEROS_UPDATES_MOUNT=
fi
place=$POWEROS_UPDATES
[ -n "$place" ] || die "no place to publish to: set POWEROS_UPDATES, or write POWEROS_UPDATES=<directory> into $settings"
if [ -n "$POWEROS_UPDATES_MOUNT" ]; then
	mountpoint -q "$place" || die "$place is not mounted: $POWEROS_UPDATES_MOUNT"
fi
[ -d "$place" ] || die "$place is not there"
share=$place/packages

if [ "${1:-}" = all ]; then
	boards=$packaged
elif [ $# -gt 0 ]; then
	boards=$*
else
	boards=
	if [ -d "$share" ]; then
		for dir in "$share"/*/; do
			[ -d "$dir" ] && boards="$boards $(basename "$dir")"
		done
	fi
fi
[ -n "$boards" ] || die "no board named, and none in $share yet: name them, or all"

for board in $boards; do
	case " $packaged " in
	*" $board "*) ;;
	*) die "$board has no package; the boards that do: $packaged" ;;
	esac
	[ "$board" != rpi_cm5 ] || [ -f "$cm5_dtb" ] || die "rpi_cm5's package needs $cm5_dtb ($fetch)"
	if [ "$board" = rpi_cm4 ]; then
		for file in $cm4_files; do
			[ -f "$cm4_boot/$file" ] || die "rpi_cm4's package needs $cm4_boot/$file ($fetch)"
		done
	fi
	if [ "$board" = rpi4b ]; then
		for file in $pi4b_files; do
			[ -f "$pi4b_boot/$file" ] || die "rpi4b's package needs $pi4b_boot/$file ($fetch)"
		done
	fi
done

echo "== checking every board"
(cd "$root" && ./zig build check-all)

for board in $boards; do
	out=$root/release/package-$board
	echo "== $board: building"
	rm -rf "$out"
	set --
	case $board in
	rpi_cm5) set -- "-Dboot=$cm5_dtb" ;;
	rpi_cm4) for file in $cm4_files; do set -- "$@" "-Dboot=$cm4_boot/$file"; done ;;
	# Under its path in boot/: the overlay belongs in overlays/.
	rpi4b) for file in $pi4b_files; do set -- "$@" "-Dboot=$file=$pi4b_boot/$file"; done ;;
	esac
	(cd "$root" && ./zig build package -Dboard="$board" "$@")
	[ -f "$out/manifest" ] || die "$board: the build left no $out/manifest"
	line=$(grep -v '^#' "$out/manifest" | head -n 1)
	case " $line " in
	*" BOARD=$board "*) ;;
	*) die "$board: the manifest is for another board: $line" ;;
	esac
done

for board in $boards; do
	out=$root/release/package-$board
	dest=$share/$board
	echo "== $board: to $dest"
	mkdir -p "$dest"
	rsync -a --delete "$out/" "$dest/"
	here_files=$(files "$out")
	there_files=$(files "$dest")
	here_bytes=$(bytes "$out")
	there_bytes=$(bytes "$dest")
	[ "$here_files" -eq "$there_files" ] && [ "$here_bytes" -eq "$there_bytes" ] ||
		die "$board: $dest holds $there_files files, $there_bytes bytes; the package $here_files files, $here_bytes bytes"
	echo "   $here_files files, $here_bytes bytes: C:Update FROM $POWEROS_UPDATES_VOLUME:packages/$board CHECK"
done
