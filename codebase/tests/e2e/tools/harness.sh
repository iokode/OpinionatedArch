#!/usr/bin/env bash
#
# The wiring for the end-to-end tests of the tools, as specified in
# docs/development/010-tool-end-to-end-testing.md. It installs a machine from
# the debug image once, and runs each case on a disk of its own made over that
# one: booted, unlocked, logged in to root's shell, given the packages the case
# names from the working tree's repository, and handed to the case. Starting a
# guest and driving its serial console is codebase/scripts/lib/guest.sh, and installing
# a machine in one and booting its disk is codebase/scripts/lib/machine.sh, which this
# sources.
#
# It holds no case and asserts nothing particular to one. It is sourced by
# codebase/tests/e2e/tools/run.sh, which is the command.
#
# Nothing here relies on `set -e`, for the reason guest.sh gives: a case is run
# from a function the runner calls with its status captured, so every step that
# can fail is checked where it is called and answers with a status of its own.

readonly HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

. "$HARNESS_DIR/../../../scripts/lib/guest.sh"
. "$HARNESS_DIR/../../../scripts/lib/machine.sh"

# What the guest is given while the machine is installed: the answers it is
# installed with, and nothing else.
readonly HARNESS_SHARE="$HARNESS_DIR/share"
readonly HARNESS_CONFIG="$HARNESS_SHARE/config.yaml"

# How long the steps that take longest are waited for, in seconds: the
# installation, over the network, and the packages a case names, which bring
# their dependencies from the official repositories.
readonly WAIT_INSTALL=7200
readonly WAIT_PACKAGES=1800

# The work context the harness logs in as, which is the first the answers name,
# and the secret it logs in with, which is also what the disk asks for.
harness_work_context() {
    sed -n '/^work_contexts:/,/^[^[:space:]-]/s/^[[:space:]]*-[[:space:]]*//p' "$HARNESS_CONFIG" | head -n 1
}

# Installs the machine every case runs on, from the image given, into the
# directory given: its disk and the firmware variables its boot entry is
# registered in. The machine gets the working tree's repository, and a kernel
# that also uses the serial line, before the live system powers off.
#
# The machine is installed with a network, which is what an installation from
# the debug image needs, and every guest after it has one, because the packages
# a case names bring their dependencies from the official repositories.
harness_install_machine() {
    local image="$1" dir="$2"
    local status=0

    mkdir -p "$dir"
    if ! qemu-img create -f qcow2 "$dir/disk.qcow2" "$GUEST_DISK_SIZE" >/dev/null; then
        guest_say "FAILED: the machine's disk could not be created"
        return 1
    fi
    if ! cp "$OVMF_VARS" "$dir/firmware-vars.fd"; then
        guest_say "FAILED: the firmware's variables are not at $OVMF_VARS"
        return 1
    fi

    guest_acceleration
    guest_network present || return 1
    machine_boot_medium "$image" "$dir/disk.qcow2" "$dir/firmware-vars.fd" "$HARNESS_SHARE" "$dir" || return 1

    {
        guest_wait_for_shell \
            && guest_quieten \
            && machine_mount_share \
            && guest_check "the installer installs the machine" \
                "oparch-installer --config $SHARE_MOUNT/config.yaml" "$WAIT_INSTALL" \
            && machine_give_debug_repository \
            && machine_console_on_serial \
            && machine_power_off
    } || status=1

    guest_stop

    # The files taken out of the image boot nothing once the machine is
    # installed. The transcript stays: it is what a failed installation is
    # read from.
    rm -f "$dir/vmlinuz-linux" "$dir/initramfs-linux.img"

    return "$status"
}

# Boots the case's disk, answers its passphrase with the secret given, and logs
# the harness's work context in with it, to root's shell. Every boot of a case
# has a transcript of its own, numbered, because a transcript is read from its
# start and what an earlier boot said would answer for this one.
harness_boot() {
    local secret="$1"

    CASE_BOOTS=$((CASE_BOOTS + 1))
    guest_say "booting the machine ($CASE_BOOTS)"
    machine_boot_disk "$CASE_DISK" "$CASE_VARS" "$CASE_WORK/boot-$CASE_BOOTS.log"
    machine_unlock "$secret" || return 1
    machine_log_in "$(harness_work_context)" "$secret"
}

# Powers the machine off and boots it again, with the secret given: the one the
# answers set, or the one a case changed it to. For a case whose subject is
# what the machine does when it starts, or what a change it made looks like
# from the next boot.
harness_restart() {
    machine_power_off || return 1
    harness_boot "$1"
}

# A command held to being refused: it ends with the status given, and what it
# wrote says the message given. What the machine is left as afterwards is the
# case's to check, because only the case knows what the command would have
# changed.
harness_refuses() {
    local what="$1" status="$2" message="$3" command="$4"

    guest_check "$what" \
        "out=\$( $command 2>&1 ); test \$? -eq $status && printf '%s' \"\$out\" | grep -qF -- \"$message\""
}

# One case, from a disk of its own over the machine's to a report of what
# became of it. The runner calls this once per case, in a subshell of its own,
# so what a case declares belongs to that case alone.
#
# A case is a directory holding `case.sh`, which declares its title and the
# packages it is about, and defines `case_run`, which runs the tools and says
# what is true afterwards.
harness_run_case() {
    CASE_DIR="$1"
    CASE_WORK="$2"
    local machine="$3"

    . "$CASE_DIR/case.sh"

    mkdir -p "$CASE_WORK"
    CASE_DISK="$CASE_WORK/disk.qcow2"
    CASE_VARS="$CASE_WORK/firmware-vars.fd"
    CASE_BOOTS=0

    local status=0
    if harness_prepare_case "$machine"; then
        harness_drive_case || status=$?
    else
        status=1
    fi

    guest_stop

    # The case's disk and firmware variables say nothing once the case is over.
    # The transcripts stay: they are what a failed case is read from.
    rm -f "$CASE_DISK" "$CASE_VARS"

    return "$status"
}

# A disk of the case's own, over the machine's and written to instead of it, so
# that every case starts from the machine as it was installed and leaves it so;
# and a copy of the firmware variables, which hold the entry that boots it.
harness_prepare_case() {
    local machine="$1"

    if ! qemu-img create -f qcow2 -b "$machine/disk.qcow2" -F qcow2 "$CASE_DISK" >/dev/null; then
        guest_say "FAILED: the case's disk could not be made over the machine's"
        return 1
    fi
    if ! cp "$machine/firmware-vars.fd" "$CASE_VARS"; then
        guest_say "FAILED: the machine's firmware variables could not be copied"
        return 1
    fi
    guest_acceleration
    guest_network present
}

# The shape of a case, once there is a disk to run it on.
#
# The packages are installed with the whole system brought up to date in the
# same transaction, because synchronising the databases without upgrading
# leaves the machine partly upgraded, which Arch does not support. Each of them
# is then held to being the working tree's: the version installed is the one
# the working tree's repository carries.
harness_drive_case() {
    if [ -z "${CASE_PACKAGES[*]:-}" ]; then
        guest_say "FAILED: the case names no package to try"
        return 1
    fi

    harness_boot "$(machine_secret_in "$HARNESS_CONFIG")" || return 1

    guest_check "the case's packages are installed" \
        "pacman -Syu --noconfirm --needed ${CASE_PACKAGES[*]}" "$WAIT_PACKAGES" || return 1

    guest_check "the case's packages are the working tree's" \
        "( for p in ${CASE_PACKAGES[*]}; do \
            test \"\$(pacman -Q \$p | awk '{print \$2}')\" \
                = \"\$(pacman -Si oparch-debug/\$p | awk '/^Version/ {print \$3}')\" || exit 1; \
        done )" || return 1

    case_run
}
