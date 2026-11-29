#!/usr/bin/env bash
#
# Boots a machine installed from the debug image, with what the installer
# installs taken from this working tree, so that a change to them can be tried
# on an installed system before it is merged.
#
#     scripts/vm.sh
#
# Every run installs the machine again, on a new disk: the debug image is built
# and booted, and the installer it carries installs the machine there, with the
# answers in scripts/vm-config.yaml, while this script drives it over the serial
# line. It installs over the network, because the repository the debug image
# carries holds only the packages of this tree. The installation takes the
# project's packages from that repository, oparch-debug, and the machine is
# given a copy of it, listed ahead of every other repository, so that a package
# installed on it with pacman is this tree's too. Once that is done the live
# system powers off, and the installed disk boots in its place.
#
# Both show their screen on QEMU's VNC server, on the loopback, and take QEMU's
# monitor on a Unix socket; the script says where both are when it starts. The
# live system's QEMU and the installed disk's are two processes, so a VNC client
# watching the installation is disconnected when it ends, and connects again to
# the same address to see the installed machine.
#
# What the image is and how it is built is archiso/debug/build.sh.

set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly CONFIG="$ROOT/scripts/vm-config.yaml"

readonly WORK="${XDG_CACHE_HOME:-$HOME/.cache}/oparch-vm"
readonly IMAGE_DIR="$WORK/image"
readonly SHARE="$WORK/share"
readonly DISK="$WORK/disk.qcow2"
readonly VARS="$WORK/firmware-vars.fd"
readonly MONITOR="$WORK/monitor.sock"

# The VNC display the screen is on: one of its own, so that this script and
# scripts/vm-installer.sh can run at the same time.
readonly VNC_DISPLAY=2

# How long an installation over the network is waited for.
readonly WAIT_INSTALL=3600

# The repository of this tree's packages, where archiso/debug/build.sh puts it
# on the image and where the machine is given it.
readonly REPOSITORY_DIR=/usr/share/oparch/debug

. "$ROOT/scripts/lib/guest.sh"

say() {
    printf '==> %s\n' "$*" >&2
}

# The shared secret and the work contexts, as the answers give them, to say how
# the installed machine is entered.
shared_secret() {
    sed -n 's/^shared_secret:[[:space:]]*//p' "$CONFIG" | sed -e 's/^"//' -e 's/"$//'
}

work_contexts() {
    sed -n '/^work_contexts:/,/^[^[:space:]-]/s/^[[:space:]]*-[[:space:]]*//p' "$CONFIG" |
        paste -sd, - | sed 's/,/, /g'
}

build_image() {
    rm -rf "$IMAGE_DIR"
    "$ROOT/archiso/debug/build.sh" "$IMAGE_DIR"
    image="$(ls "$IMAGE_DIR"/*.iso)"
}

# A disk with nothing on it, firmware variables of its own that the
# installation registers its boot entry in, and the answers the machine is
# installed with, in the directory the guest mounts.
prepare_machine() {
    qemu-img create -f qcow2 "$DISK" "$GUEST_DISK_SIZE" >/dev/null
    cp "$OVMF_VARS" "$VARS"

    rm -rf "$SHARE"
    mkdir -p "$SHARE"
    cp "$CONFIG" "$SHARE/config.yaml"
}

# The live system, driven over its serial line: the kernel and the initramfs
# are taken out of the image and handed over, because that is what lets the
# serial line be a console too.
#
# The image logs root in on the first console, and that login starts the
# interactive installer. It is masked on the kernel command line, so the first
# console, which is what the screen shows, is the unattended installation's
# from the moment the system starts.
boot_live() {
    local kernel="$WORK/vmlinuz-linux"
    local initramfs="$WORK/initramfs-linux.img"
    local label

    bsdtar -xOf "$image" arch/boot/x86_64/vmlinuz-linux >"$kernel"
    bsdtar -xOf "$image" arch/boot/x86_64/initramfs-linux.img >"$initramfs"
    label="$(blkid -s LABEL -o value "$image")"

    guest_acceleration
    guest_network present
    guest_screen "$VNC_DISPLAY" "$MONITOR"

    guest_start "$WORK/install.log" "$WORK/install.in" \
        "${GUEST_ACCELERATION[@]}" \
        -m "$GUEST_MEMORY" -smp "$GUEST_CPUS" \
        "${GUEST_SCREEN[@]}" -serial stdio \
        "${GUEST_NETWORK[@]}" \
        -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
        -drive "if=pflash,format=raw,file=$VARS" \
        -drive "if=virtio,format=qcow2,file=$DISK" \
        -drive "media=cdrom,readonly=on,file=$image" \
        -virtfs "local,path=$SHARE,mount_tag=$SHARE_TAG,security_model=none,readonly=on" \
        -kernel "$kernel" -initrd "$initramfs" \
        -append "archisobasedir=arch archisolabel=$label console=tty0 console=ttyS0,115200 systemd.mask=getty@tty1.service"
}

# Installs the machine, gives it the repository of this tree's packages while
# the installation is still mounted, and powers the live system off. The disk
# is only safe to boot once the guest that wrote it has gone.
install_machine() {
    guest_wait_for_shell || return 1
    guest_quieten || return 1

    guest_check "the answers reach the guest" \
        "mkdir -p $SHARE_MOUNT \
            && mount -t 9p -o trans=virtio,version=9p2000.L,ro $SHARE_TAG $SHARE_MOUNT" || return 1

    # The installation runs on the first console, which is what the screen
    # shows. What the kernel wrote there while the system started is cleared
    # first.
    guest_check "the first console is cleared for the installation" \
        "printf '\033c' >/dev/tty1" || return 1

    # The mask on the first console's login is kept under /run, and pacstrap
    # gives the target the live system's /run: left there, it stops the systemd
    # package enabling the login on the installed system's first console. It is
    # removed before the installation, and the live console stays as it is,
    # because systemd read the mask when the system started.
    guest_check "the mask on the first console's login is out of the installation's way" \
        "rm /run/systemd/generator.early/getty@tty1.service" || return 1

    # Under `script`, which gives the installer a terminal of its own, so what it
    # writes reaches the screen as it is written, and keeps a copy of it, so a
    # failure can still be read once the guest has gone.
    if ! guest_check "the installer installs the machine" \
            "script -qefc 'oparch-installer --config $SHARE_MOUNT/config.yaml' /run/oparch-install.log \
                </dev/null >/dev/tty1" "$WAIT_INSTALL"; then
        guest_run "cat /run/oparch-install.log" || :
        return 1
    fi

    # The medium is gone once the machine boots, so the machine keeps a copy of
    # the repository, at the path the image has it, and lists it ahead of the
    # project's repository, which the installer puts first.
    guest_check "the machine installs this tree's packages from a repository of its own" \
        "mkdir -p /mnt$(dirname "$REPOSITORY_DIR") \
            && cp -r $REPOSITORY_DIR /mnt$REPOSITORY_DIR \
            && sed -i 's|^\[oparch\]\$|[oparch-debug]\nSigLevel = Never\nServer = file://$REPOSITORY_DIR\n\n&|' /mnt/etc/pacman.conf" || return 1

    guest_say "powering the live system off"
    guest_send poweroff
    guest_wait_for_exit
}

# The installed disk, booted on its own the way the machine would be: by the
# entry the installation registered with the firmware.
boot_disk() {
    qemu-system-x86_64 \
        "${GUEST_ACCELERATION[@]}" \
        -m "$GUEST_MEMORY" -smp "$GUEST_CPUS" \
        "${GUEST_SCREEN[@]}" \
        "${GUEST_NETWORK[@]}" \
        -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
        -drive "if=pflash,format=raw,file=$VARS" \
        -drive "if=virtio,format=qcow2,file=$DISK"
}

mkdir -p "$WORK"

build_image
prepare_machine

say "Installing a machine from $(basename "$image")"
say "The screen shows the installation; once it is done, the installed disk boots on the same display."
boot_live
trap guest_stop EXIT

if ! install_machine; then
    say "The machine could not be installed. What the serial line said is in $WORK/install.log"
    exit 1
fi
trap - EXIT

say "The display shows the installed machine. The disk asks for $(shared_secret), and $(work_contexts) log in with it."
boot_disk
