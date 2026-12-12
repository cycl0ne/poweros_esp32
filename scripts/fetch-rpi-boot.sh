#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Fetch what a Raspberry Pi's firmware reads from the boot partition
# besides the kernel and config.txt, which this tree does not hold and a
# release package of those boards carries in boot/
# (scripts/publish-packages.sh hands each to the build as -Dboot=):
#
#   toolchain/cm5-boot    the Compute Module 5's device tree on its IO
#                         board, bcm2712-rpi-cm5-cm5io.dtb
#   toolchain/cm4-boot    the Compute Module 4's device tree,
#                         bcm2711-rpi-cm4.dtb, and the VideoCore firmware
#                         the BCM2711 starts, start4.elf and fixup4.dat
#   toolchain/rpi4b-boot  the Pi 4 Model B's device tree,
#                         bcm2711-rpi-4-b.dtb, the same firmware, and the
#                         overlay that puts the PL011 on the header's
#                         pins, overlays/disable-bt.dtbo
#
# All of it is Raspberry Pi's firmware repository's boot/
# (https://github.com/raspberrypi/firmware), each file at a pinned commit
# and checked against its sha256: the VideoCore firmware, the CM4's
# device tree and the overlay at one, the CM5's and the 4B's device trees
# at a later one each - the ones the boards were brought up with. With
# the firmware comes the licence for passing it on, LICENCE.broadcom; the
# device trees and the overlay are built from Raspberry Pi's Linux tree
# (GPL-2.0). Nothing of it is committed, and no disk image needs it:
# without it `./zig build package` leaves those files out of a Pi's
# package, and scripts/publish-packages.sh refuses the board.
set -eu

firmware=495ed912a33f11b9122481da7ef8178c3d76eacc
cm5_tree=f72c4f4291502627265132b98db5657608594d34
pi4b_tree=f2491b71ed49880cc8285e41e03f81b163c6cd59
raw="https://raw.githubusercontent.com/raspberrypi/firmware"

root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$root/toolchain/cm5-boot" "$root/toolchain/cm4-boot" "$root/toolchain/rpi4b-boot/overlays"
cd "$root/toolchain"

# get <commit> <file in boot/> <where to>
get() { curl -sSfL -o "$3" "$raw/$1/boot/$2"; }

get "$cm5_tree" bcm2712-rpi-cm5-cm5io.dtb cm5-boot/bcm2712-rpi-cm5-cm5io.dtb

get "$firmware" bcm2711-rpi-cm4.dtb cm4-boot/bcm2711-rpi-cm4.dtb
get "$firmware" start4.elf cm4-boot/start4.elf
get "$firmware" fixup4.dat cm4-boot/fixup4.dat
get "$firmware" LICENCE.broadcom cm4-boot/LICENCE.broadcom

# The 4B starts the same firmware as the CM4.
get "$pi4b_tree" bcm2711-rpi-4-b.dtb rpi4b-boot/bcm2711-rpi-4-b.dtb
get "$firmware" overlays/disable-bt.dtbo rpi4b-boot/overlays/disable-bt.dtbo
cp cm4-boot/start4.elf cm4-boot/fixup4.dat cm4-boot/LICENCE.broadcom rpi4b-boot/

sha256sum -c --quiet <<'SUMS'
b297f9516345eb4eb22d22f4c364fcb3705970f28b6d87875583dadf37fbb3ac  cm5-boot/bcm2712-rpi-cm5-cm5io.dtb
dda5429988864e911304acae4c60c9866628bf8175fb6361ccbaceafedcd1c75  cm4-boot/bcm2711-rpi-cm4.dtb
3484b5ddc0f655e0e562680b7e2462ec21177763cc2d884b37d31e53b800bb02  cm4-boot/start4.elf
c571fe712649b66409a4834b06af39dcef8dca6727e3abc10c6043f02028b5e5  cm4-boot/fixup4.dat
c7283ff51f863d93a275c66e3b4cb08021a5dd4d8c1e7acc47d872fbe52d3d6b  cm4-boot/LICENCE.broadcom
9b572c00662cd3acab6a2b1ae5187bfb30faa78c3d3f0ded17e6910a5541d8fb  rpi4b-boot/bcm2711-rpi-4-b.dtb
3484b5ddc0f655e0e562680b7e2462ec21177763cc2d884b37d31e53b800bb02  rpi4b-boot/start4.elf
c571fe712649b66409a4834b06af39dcef8dca6727e3abc10c6043f02028b5e5  rpi4b-boot/fixup4.dat
c7283ff51f863d93a275c66e3b4cb08021a5dd4d8c1e7acc47d872fbe52d3d6b  rpi4b-boot/LICENCE.broadcom
ea69d22dedc607fee75eec57d8a4cc0f0eab93cd75393e61a64c49fbac912d02  rpi4b-boot/overlays/disable-bt.dtbo
SUMS
echo "The Raspberry Pis' boot files in $root/toolchain/cm5-boot, cm4-boot and rpi4b-boot"
