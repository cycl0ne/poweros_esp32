#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Set up a fresh checkout in one go: the Zig toolchain and everything
# the boards' disks carry from outside the tree - the fonts, the icons,
# the emoji's names, the root certificates and the firmware the drivers
# load -, with what a Raspberry Pi's package carries in boot/. Each step
# is a script of its own under scripts/, which pins and checks what it
# fetches into toolchain/.
#
#   scripts/setup.sh                  the toolchain and the disks' files
#   scripts/setup.sh fonts icons      the steps named
#   scripts/setup.sh emulators tests  groups of steps (--list names them)
#   scripts/setup.sh all              every step
#   scripts/setup.sh --skip amdgpu    the toolchain and the disks' files but those
#   scripts/setup.sh --force fonts    a step again, done or not
#   scripts/setup.sh --list           the steps, their groups, which are done
#
# The groups: `toolchain` and `disk`, which run when nothing is named;
# `emulators` - Espressif's QEMU for the ESP32-S3, built here (it needs a
# C compiler and the libraries README.md lists), and esp-emulator for the
# ESP32-P4 -; `tests`, the data the host tests read where it is there;
# `extras` - the songs and films `./zig build card` puts on Work: (some
# 4 GB), scripts/qemu-web.sh's VNC client, what tools/htmlgen makes the
# html module's tables from, and real pages laid out by
# google-chrome-stable for `./zig build html-corpus`.
# scripts/fetch-brotli.sh is in none of them: it writes a committed file.
#
# Run again, it runs only what is not done: a step that ended well
# leaves a mark in toolchain/.setup/ holding the sha256 of its script,
# and is done while that mark matches and what it fetched is there - a
# step whose script has changed since (another pinned version), whose
# files were removed, or that failed runs again. A step that fails does
# not stop the others; the summary at the end names it, and the script
# then ends with 1.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
marks="$root/toolchain/.setup"
tab=$(printf '\t')

# name, group, the file whose sha256 marks the step done, what it
# fetches into, the command, what it is for.
steps="zig	toolchain	zig	toolchain/zig	./zig version	the Zig toolchain the build runs on
fonts	disk	scripts/fetch-fonts.sh	toolchain/fonts	sh scripts/fetch-fonts.sh	the disks' fonts
icons	disk	scripts/fetch-icons.sh	toolchain/icons	sh scripts/fetch-icons.sh	the desktop's icons
emoji	disk	scripts/fetch-emoji.sh	toolchain/emoji	sh scripts/fetch-emoji.sh	the emoji list and their names (LOCALE:Emoji)
certs	disk	scripts/fetch-certs.sh	toolchain/certs	sh scripts/fetch-certs.sh	the root certificates of the trust store
wifi	disk	scripts/fetch-wifi.sh	toolchain/espressif-wifi	sh scripts/fetch-wifi.sh	the ESP32-S3 radio's vendor libraries
aic8800	disk	scripts/fetch-aic8800.sh	toolchain/aic8800	sh scripts/fetch-aic8800.sh	the AIC8800 USB Wi-Fi stick's firmware
cyw43455	disk	scripts/fetch-cyw43455.sh	toolchain/cyw43455	sh scripts/fetch-cyw43455.sh	the Raspberry Pis' Wi-Fi and Bluetooth firmware
rpi-boot	disk	scripts/fetch-rpi-boot.sh	toolchain/rpi4b-boot	sh scripts/fetch-rpi-boot.sh	the Raspberry Pis' device trees and VideoCore firmware (their packages' boot/)
mt7922	disk	scripts/fetch-mt7922.sh	toolchain/mt7922	sh scripts/fetch-mt7922.sh	the MT7922's Wi-Fi and Bluetooth firmware
vpu	disk	scripts/fetch-vpu.sh	toolchain/wave511	sh scripts/fetch-vpu.sh	the JH7110's video decoder firmware
amdgpu	disk	scripts/fetch-amdgpu.sh	toolchain/amdgpu	sh scripts/fetch-amdgpu.sh	the AMD graphics firmware
pciids	disk	scripts/fetch-pciids.sh	toolchain/pciids	sh scripts/fetch-pciids.sh	the PCI ID list for C:PCIInfo
unicode	tests	scripts/fetch-unicode.sh	toolchain/unicode	sh scripts/fetch-unicode.sh	the Unicode Character Database (foldgen, host tests)
css-tests	tests	scripts/fetch-css-tests.sh	toolchain/css-parsing-tests	sh scripts/fetch-css-tests.sh	css-parsing-tests (host tests)
html5lib-tests	tests	scripts/fetch-html5lib-tests.sh	toolchain/html5lib-tests	sh scripts/fetch-html5lib-tests.sh	html5lib-tests (host tests)
wpt	tests	scripts/fetch-wpt.sh	toolchain/wpt	sh scripts/fetch-wpt.sh	web-platform-tests' parts (host tests, reftests)
xmlts	tests	scripts/fetch-xmlts.sh	toolchain/xmlts	sh scripts/fetch-xmlts.sh	the XML conformance suite (host tests)
commonmark	tests	scripts/fetch-commonmark.sh	toolchain/commonmark	sh scripts/fetch-commonmark.sh	CommonMark's and GitHub's examples (host tests)
svg-suite	tests	scripts/fetch-svg-suite.sh	toolchain/svg-suite	sh scripts/fetch-svg-suite.sh	resvg's test suite (./zig build svg-suite)
esp-emu	emulators	scripts/fetch-esp-emu.sh	toolchain/esp-emu	sh scripts/fetch-esp-emu.sh	esp-emulator and the ROM it boots (./zig build emu)
qemu	emulators	scripts/build-qemu.sh	toolchain/qemu	sh scripts/build-qemu.sh	Espressif QEMU for the ESP32-S3, built here
examples	extras	scripts/fetch-examples.sh	toolchain/examples	sh scripts/fetch-examples.sh	songs and films for a card's Work: (some 4 GB)
novnc	extras	scripts/fetch-novnc.sh	toolchain/novnc	sh scripts/fetch-novnc.sh	noVNC for scripts/qemu-web.sh
whatwg	extras	scripts/fetch-whatwg.sh	toolchain/whatwg	sh scripts/fetch-whatwg.sh	the WHATWG's tables for tools/htmlgen
corpus	extras	scripts/fetch-html-corpus.py	toolchain/html-corpus	python3 -I scripts/fetch-html-corpus.py	real pages laid out by Chrome (./zig build html-corpus)"

usage() {
    sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
    exit "$1"
}

sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1"
    else
        shasum -a 256 "$1"
    fi | cut -d' ' -f1
}

# Whether the step of these fields is done.
isDone() {
    [ -f "$marks/$1" ] && [ -e "$root/$4" ] && [ "$(cat "$marks/$1")" = "$(sha256 "$root/$3")" ]
}

# Whether `$1` is among the words of `$2`.
among() {
    case " $2 " in *" $1 "*) return 0 ;; esac
    return 1
}

force=0
list=0
skipping=0
named=""
skipped=""
for arg in "$@"; do
    case $arg in
    --force) force=1 ;;
    --list) list=1 ;;
    --skip) skipping=1 ;;
    -h | --help) usage 0 ;;
    -*) echo "setup: no option $arg" >&2; usage 1 ;;
    *)
        if [ "$arg" != all ] && ! printf '%s\n' "$steps" | cut -f1,2 | tr '\t' '\n' | grep -qx -- "$arg"; then
            echo "setup: no step $arg (scripts/setup.sh --list)" >&2
            exit 1
        fi
        if [ $skipping = 1 ]; then skipped="$skipped $arg"; else named="$named $arg"; fi
        ;;
    esac
done

if [ $list = 1 ]; then
    printf '%s\n' "$steps" | while IFS=$tab read -r name group file out command what; do
        if isDone "$name" "$group" "$file" "$out"; then state=done; else state=-; fi
        printf '%-15s %-10s %-5s %s\n' "$name" "$group" "$state" "$what"
    done
    exit 0
fi

for tool in curl git tar python3; do
    command -v "$tool" >/dev/null 2>&1 || echo "setup: $tool is missing; the steps that use it will fail" >&2
done

mkdir -p "$marks"
ran=""
done_already=""
failed=""
# The steps are read from a file of their own, so that a step's command
# reading its standard input cannot eat the list.
list_file=$(mktemp)
trap 'rm -f "$list_file"' EXIT
printf '%s\n' "$steps" >"$list_file"
while IFS=$tab read -r name group file out command what; do
    # Nothing named: the toolchain and the disks' files.
    wanted=${named:-toolchain disk}
    if ! among all "$wanted"; then
        among "$name" "$wanted" || among "$group" "$wanted" || continue
    fi
    among "$name" "$skipped" && continue
    among "$group" "$skipped" && continue
    if [ $force = 0 ] && isDone "$name" "$group" "$file" "$out"; then
        done_already="$done_already $name"
        continue
    fi
    echo
    echo "=== $name: $what"
    rm -f "$marks/$name"
    if (cd "$root" && sh -c "$command") </dev/null; then
        sha256 "$root/$file" >"$marks/$name"
        ran="$ran $name"
    else
        failed="$failed $name"
    fi
done <"$list_file"

echo
[ -n "$ran" ] && echo "set up:       $ran"
[ -n "$done_already" ] && echo "done already: $done_already"
if [ -n "$failed" ]; then
    echo "failed:       $failed"
    echo "(run scripts/setup.sh again for those, or their own script to see why)"
    exit 1
fi
echo "Everything asked for is set up: ./zig build help lists what to build."
