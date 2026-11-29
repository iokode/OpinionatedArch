#!/usr/bin/env bash
#
# Every run the document refuses, refused with its status and its message: a
# user other than root, no name, a name that is not a valid username, and the
# reserved name. Afterwards there is no account, home or fstab line that was
# not there before.

readonly CASE_TITLE="oparch-work-context-create refuses what it cannot make, and makes nothing."
readonly CASE_PACKAGES=(oparch-work-context-create)

case_run() {
    guest_check "what the machine has before is kept to compare with" \
        'cp /etc/fstab /root/fstab.before && getent passwd > /root/passwd.before \
            && btrfs subvolume list / > /root/subvolumes.before' || return 1

    harness_refuses "a user other than root is refused" 1 \
        "error: oparch-work-context-create must be run as root" \
        'runuser -u personal -- oparch-work-context-create second' || return 1

    harness_refuses "a command line without a name is refused" 2 \
        "error: the name of the work context to create is required" \
        'oparch-work-context-create' || return 1

    harness_refuses "a name that is not a valid username is refused" 1 \
        "error: Invalid work context name: Second" \
        'oparch-work-context-create Second' || return 1

    harness_refuses "the reserved name is refused" 1 \
        "error: Work context name 'system' is reserved." \
        'oparch-work-context-create system' || return 1

    guest_check "the machine has the accounts, the subvolumes and the fstab it had" \
        'cmp /etc/fstab /root/fstab.before \
            && getent passwd | cmp - /root/passwd.before \
            && btrfs subvolume list / | cmp - /root/subvolumes.before'
}
