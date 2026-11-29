#!/usr/bin/env bash
#
# A work context made by oparch-work-context-create, with files in its home and
# a manual snapshot of it, removed keeping its home in the first work context's:
# the copy is where the tool says, whole and owned by the work context that
# keeps it, and the account, its group, the mount, the fstab entry, the
# directory, the subvolume and the snapshot scope with its label are gone.
# fstab is then the one the machine had before the work context was made.

readonly CASE_TITLE="oparch-work-context-remove removes a work context and everything that went with it, keeping its home where it is told."
readonly CASE_PACKAGES=(oparch-work-context-create oparch-work-context-remove oparch-work-context-list oparch-snapshot-create)

case_run() {
    guest_check "a work context is made, with files in its home and a manual snapshot of it" \
        'cp /etc/fstab /root/fstab.before \
            && oparch-work-context-create second \
            && runuser -u second -- sh -c "echo notes > /home/second/notes && echo hidden > /home/second/.hidden" \
            && oparch-snapshot-create home second --justification "before it is removed" \
            && grep -qF "\"home/second/manual/@" /snapshots/labels.json' || return 1

    guest_check "the tool removes it and prints where the home was kept" \
        'test "$(oparch-work-context-remove second --preserve-home personal)" \
            = /home/personal/other-contexts-home-data/second' || return 1

    guest_check "the copy holds the home, hidden files included, owned by the work context that keeps it" \
        'kept=/home/personal/other-contexts-home-data \
            && test "$(cat $kept/second/notes)" = notes && test "$(cat $kept/second/.hidden)" = hidden \
            && test "$(stat -c %U:%G $kept)" = personal:personal \
            && test -z "$(find $kept/second \! -user personal -o \! -group personal)"' || return 1

    guest_check "the account and its group are gone" \
        '! getent passwd second && ! getent group second && ! getent group work-contexts | grep -q second' || return 1

    guest_check "the mount, the directory and the subvolume are gone" \
        '! findmnt /home/second && ! test -e /home/second \
            && ! btrfs subvolume list / | awk "{print \$NF}" | grep -qx home/@second' || return 1

    guest_check "fstab is the one the machine had before the work context was made" \
        'cmp /etc/fstab /root/fstab.before' || return 1

    guest_check "the snapshot scope and its label are gone" \
        '! test -e /snapshots/home/second && ! grep -qF "home/second/" /snapshots/labels.json' || return 1

    guest_check "oparch-work-context-list names only the work context that is left" \
        'test "$(oparch-work-context-list)" = personal'
}
