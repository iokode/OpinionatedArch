#!/usr/bin/env bash
#
# A work context made by the tool is made as the installation makes one: the
# account with its groups, its shell and the shared secret as its password, its
# home subvolume mounted and written into fstab the way the installation's home
# is, owned by it, and its two snapshot paths. oparch-work-context-list, run by
# a work context, then names both, and the home is mounted again when the
# machine starts.

readonly CASE_TITLE="oparch-work-context-create makes a work context as the installation makes one, and oparch-work-context-list names it."
readonly CASE_PACKAGES=(oparch-work-context-create oparch-work-context-list)

case_run() {
    local secret
    secret="$(machine_secret_in "$HARNESS_CONFIG")"

    guest_check "the tool makes the work context" \
        'oparch-work-context-create second' || return 1

    guest_check "the account has its home, its shell and its groups" \
        '( test "$(getent passwd second | cut -d: -f6,7)" = /home/second:/bin/bash \
            && test "$(id -gn second)" = second \
            && for g in wheel dotfiles work-contexts; do id -nG second | tr " " "\n" | grep -qx $g || exit 1; done )' || return 1

    guest_check "the account has the shared secret as its password" \
        "printf '%s\0' '$secret' | unix_chkpwd second nullok" || return 1

    guest_check "its home is the subvolume home/@second, mounted at /home/second" \
        'btrfs subvolume list / | awk "{print \$NF}" | grep -qx home/@second \
            && findmnt -no SOURCE /home/second | grep -q "\[/home/@second\]"' || return 1

    # genfstab writes every home alike, so the new line is the installation's
    # line for the first work context with the subvolume's name and number its
    # own.
    guest_check "fstab mounts it the way it mounts the installation's home" \
        'mine=$(awk "\$2 == \"/home/second\"" /etc/fstab | sed "s/subvolid=[0-9]*//; s/second/X/g") \
            && theirs=$(awk "\$2 == \"/home/personal\"" /etc/fstab | sed "s/subvolid=[0-9]*//; s/personal/X/g") \
            && test -n "$mine" && test "$mine" = "$theirs"' || return 1

    guest_check "the home is owned by the work context" \
        'test "$(stat -c %U:%G /home/second)" = second:second' || return 1

    guest_check "its snapshot paths are there" \
        'test -d /snapshots/home/second/automatic && test -d /snapshots/home/second/manual' || return 1

    guest_check "oparch-work-context-list, run by a work context, names both" \
        'test "$(runuser -u personal -- oparch-work-context-list | sort | tr "\n" " ")" = "personal second "' || return 1

    harness_restart "$secret" || return 1

    guest_check "the home is mounted again when the machine starts" \
        'findmnt -no SOURCE /home/second | grep -q "\[/home/@second\]"'
}
