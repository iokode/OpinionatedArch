#!/usr/bin/env bash
#
# Installing a machine in a guest and booting the disk that was installed, on
# top of codebase/scripts/lib/guest.sh, which whoever sources this has sourced first. The
# two end-to-end suites use it: the image's, in codebase/tests/e2e/image/, to hold an
# installation to what it promises, and the tools', in codebase/tests/e2e/tools/, to have
# a machine to try the tools on. codebase/scripts/vm.sh uses it to give the machine it
# installs the repository of the working tree's packages.
#
# Nothing here relies on `set -e`, for the reason guest.sh gives: every step
# that can fail is checked where it is called and answers with a status of its
# own.

# The disk a guest installs onto is attached over virtio, so the guest calls it
# `/dev/vda` and a configuration names it there.
readonly MACHINE_DISK_DEVICE=/dev/vda

# Where the installation leaves the target mounted in the live system.
readonly MACHINE_TARGET=/mnt

# The repository of the working tree's packages, where codebase/archiso/debug/build.sh
# puts it on the debug image and where a machine installed from that image is
# given it.
readonly MACHINE_DEBUG_REPOSITORY=/usr/share/oparch/debug

# How long an installed machine is waited for, in seconds: to ask for its
# passphrase once it is booted, and to reach a login once it is answered.
readonly WAIT_PASSPHRASE=900
readonly WAIT_LOGIN=900

# The shared secret a configuration file gives the installer: what unlocks the
# disk and what every work context logs in with is then written once, where the
# installation is described.
machine_secret_in() {
    sed -n 's/^shared_secret:[[:space:]]*//p' "$1" | sed -e 's/^"//' -e 's/"$//'
}

# Boots an installation image with a disk to install onto and a directory of
# the host the guest can mount. Its transcript and the files taken out of the
# image are kept in the work directory given.
#
# The kernel and the initramfs are taken out of the image and handed to the
# guest directly, because that is what allows `console=ttyS0` on the kernel
# command line. The medium's own boot menu carries no such thing, and editing
# it would be editing the image.
machine_boot_medium() {
    local image="$1" disk="$2" vars="$3" share="$4" work="$5"
    local kernel="$work/vmlinuz-linux"
    local initramfs="$work/initramfs-linux.img"

    if ! bsdtar -xOf "$image" arch/boot/x86_64/vmlinuz-linux >"$kernel"; then
        guest_say "FAILED: the image carries no arch/boot/x86_64/vmlinuz-linux"
        return 1
    fi
    if ! bsdtar -xOf "$image" arch/boot/x86_64/initramfs-linux.img >"$initramfs"; then
        guest_say "FAILED: the image carries no arch/boot/x86_64/initramfs-linux.img"
        return 1
    fi

    # How the live system finds the medium it was booted from: by the label the
    # image carries, which is read from the image rather than written down here
    # because it is dated and changes with every build.
    local label
    label="$(blkid -s LABEL -o value "$image")"
    if [ -z "$label" ]; then
        guest_say "FAILED: the image carries no label for the live system to find it by"
        return 1
    fi

    guest_start "$work/medium.log" "$work/medium.in" \
        "${GUEST_ACCELERATION[@]}" \
        -m "$GUEST_MEMORY" -smp "$GUEST_CPUS" \
        -nographic -serial mon:stdio \
        "${GUEST_NETWORK[@]}" \
        -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
        -drive "if=pflash,format=raw,file=$vars" \
        -drive "if=virtio,format=qcow2,file=$disk" \
        -drive "media=cdrom,readonly=on,file=$image" \
        -virtfs "local,path=$share,mount_tag=$SHARE_TAG,security_model=none,readonly=on" \
        -kernel "$kernel" -initrd "$initramfs" \
        -append "archisobasedir=arch archisolabel=$label console=ttyS0,115200"
}

# Mounts, in the live system, the directory of the host the guest was given.
machine_mount_share() {
    guest_check "what the guest is given is mounted" \
        "mkdir -p $SHARE_MOUNT \
            && mount -t 9p -o trans=virtio,version=9p2000.L,ro $SHARE_TAG $SHARE_MOUNT"
}

# Gives the installed machine, while the installation is still mounted, the
# repository of the working tree's packages the debug image carries. The medium
# is gone once the machine boots, so the machine keeps a copy of it, at the path
# the image has it, and lists it ahead of the project's repository, which the
# installer puts first.
machine_give_debug_repository() {
    guest_check "the machine installs the working tree's packages from a repository of its own" \
        "mkdir -p $MACHINE_TARGET$(dirname "$MACHINE_DEBUG_REPOSITORY") \
            && cp -r $MACHINE_DEBUG_REPOSITORY $MACHINE_TARGET$MACHINE_DEBUG_REPOSITORY \
            && sed -i 's|^\[oparch\]\$|[oparch-debug]\nSigLevel = Never\nServer = file://$MACHINE_DEBUG_REPOSITORY\n\n&|' \
                $MACHINE_TARGET/etc/pacman.conf"
}

# The installed machine writes where a screen would be, so its kernel is told
# to use the serial line as well. What says so is the file the installer
# generates per machine, beside the menu the project ships — the menu is what
# the image's suite tests and nothing here touches it — and the setting is added
# to what that file already carries rather than replacing it.
machine_console_on_serial() {
    guest_check "the installed kernel is told to use the serial line" \
        "echo 'set linux_extra=\"\$linux_extra console=ttyS0,115200\"' \
            >> $MACHINE_TARGET/boot/OpinionatedArch/grub/oparch.cfg"
}

# Powers the guest off from its shell and waits for it to go. A disk is only
# safe to boot again once the process holding it has gone.
machine_power_off() {
    guest_say "powering the guest off"
    guest_send poweroff
    guest_wait_for_exit
}

# Boots an installed disk on its own, the way the machine would be: no medium,
# and no kernel handed in from outside. What starts it is the bootloader the
# installation put on the disk and the entry it registered with the firmware,
# which is why the guest is given the firmware variables the installation wrote.
machine_boot_disk() {
    local disk="$1" vars="$2" log="$3"

    guest_start "$log" "${log%.log}.in" \
        "${GUEST_ACCELERATION[@]}" \
        -m "$GUEST_MEMORY" -smp "$GUEST_CPUS" \
        -nographic -serial mon:stdio \
        "${GUEST_NETWORK[@]}" \
        -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
        -drive "if=pflash,format=raw,file=$vars" \
        -drive "if=virtio,format=qcow2,file=$disk"
}

# Answers a booted machine's passphrase and waits for its login.
#
# What is waited for is the hook's own announcement and not the prompt that
# follows it. A machine installed with a return message boots Plymouth, and
# Plymouth takes the asking: the announcement is still written to this console
# and the prompt is not, so waiting for the prompt waits for a machine that is
# already asking.
machine_unlock() {
    local passphrase="$1"

    if ! guest_expect "A password is required to access the cryptroot volume" \
            "$WAIT_PASSPHRASE"; then
        guest_say "FAILED: the installed machine never asked for its passphrase"
        return 1
    fi
    guest_say "ok: the installed machine asked for its passphrase"

    guest_send "$passphrase"

    if ! guest_expect "login:" "$WAIT_LOGIN"; then
        guest_say "FAILED: the installed machine never reached a login"
        return 1
    fi
    guest_say "ok: the installed machine reached a login"
}

# Logs a work context in on the serial line and takes root's shell from it.
# Root's own account is locked, and a work context's sudo asks for nothing, as
# Work Contexts and Accounts decides; the shell is then quietened the way
# guest.sh quietens any other.
machine_log_in() {
    local user="$1" password="$2"

    guest_send "$user"
    if ! guest_expect "Password:" "$WAIT_LOGIN"; then
        guest_say "FAILED: the login never asked for $user's password"
        return 1
    fi
    guest_send "$password"
    if ! guest_prod "" "$WAIT_LOGIN"; then
        guest_say "FAILED: $user never reached a shell on the serial console"
        return 1
    fi
    guest_send "exec sudo -i"
    guest_quieten || return 1
    guest_check "the shell is root's, taken from $user with sudo" 'test "$(id -u)" = 0'
}
