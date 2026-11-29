#!/usr/bin/env bash
#
# Every run the document refuses, refused with its status and its message: a
# user other than root, no name, a name that is not a work context, the last
# work context, a target that is not a work context, and a target that is the
# work context being removed. Afterwards the work context that was to be
# removed is all there.

readonly CASE_TITLE="oparch-work-context-remove refuses what it must not remove, and removes nothing."
readonly CASE_PACKAGES=(oparch-work-context-create oparch-work-context-remove)

case_run() {
    harness_refuses "the last work context is refused" 1 \
        "error: 'personal' is the last work context of this machine" \
        'oparch-work-context-remove personal' || return 1

    guest_check "a second work context is made" \
        'oparch-work-context-create second && cp /etc/fstab /root/fstab.before' || return 1

    harness_refuses "a user other than root is refused" 1 \
        "error: oparch-work-context-remove must be run as root" \
        'runuser -u personal -- oparch-work-context-remove second' || return 1

    harness_refuses "a command line without a name is refused" 2 \
        "error: the name of the work context to remove is required" \
        'oparch-work-context-remove' || return 1

    harness_refuses "a name that is not a work context is refused" 1 \
        "error: 'ghost' is not a work context of this machine" \
        'oparch-work-context-remove ghost' || return 1

    harness_refuses "a target that is not a work context is refused" 1 \
        "error: 'ghost' is not a work context of this machine" \
        'oparch-work-context-remove second --preserve-home ghost' || return 1

    harness_refuses "a target that is the work context being removed is refused" 1 \
        "error: the home of 'second' cannot be kept in the home of the work context being removed" \
        'oparch-work-context-remove second --preserve-home second' || return 1

    guest_check "the work context is all there" \
        'getent passwd second && findmnt /home/second \
            && btrfs subvolume list / | awk "{print \$NF}" | grep -qx home/@second \
            && cmp /etc/fstab /root/fstab.before'
}
