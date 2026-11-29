#!/usr/bin/env bash
#
# The two things a removal can be told to keep. With --preserve-snapshots the
# snapshot scope of the work context stays, its label included. With
# --preserve-home, when the path the copy would take is already there, the
# copy goes to the first free path beside it, and the tool prints that one.

readonly CASE_TITLE="oparch-work-context-remove keeps the snapshots it is told to, and keeps a home beside one already kept."
readonly CASE_PACKAGES=(oparch-work-context-create oparch-work-context-remove oparch-snapshot-create)

case_run() {
    guest_check "a work context is made, with a manual snapshot of its home" \
        'oparch-work-context-create second \
            && snapshot=$(oparch-snapshot-create home second --justification "kept after the removal")' || return 1

    guest_check "a copy of a home called second is already kept, and second-0 too" \
        'mkdir -p /home/personal/other-contexts-home-data/second /home/personal/other-contexts-home-data/second-0' || return 1

    guest_check "the tool removes it and prints the first free path beside them" \
        'test "$(oparch-work-context-remove second --preserve-home personal --preserve-snapshots)" \
            = /home/personal/other-contexts-home-data/second-1' || return 1

    guest_check "the copy is at that path" \
        'test -d /home/personal/other-contexts-home-data/second-1 \
            && test "$(stat -c %U:%G /home/personal/other-contexts-home-data/second-1)" = personal:personal' || return 1

    guest_check "the snapshot and its label are still there" \
        'btrfs subvolume show "$snapshot" >/dev/null \
            && grep -qF "\"${snapshot#/snapshots/}\":\"kept after the removal\"" /snapshots/labels.json' || return 1

    guest_check "the account is gone" \
        '! getent passwd second'
}
