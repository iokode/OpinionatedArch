#!/usr/bin/env bash
#
# The pacman trigger installed, a package installed: the transaction took one
# automatic snapshot of the system, and what the tool printed is in pacman's
# output, in pacman's log and in the journal under oparch-snapshot-create. A
# snapshot that cannot be taken, because the snapshots are read-only, is
# reported in the same places, and the transaction goes on.

readonly CASE_TITLE="oparch-snapshot-trigger-pacman takes an automatic snapshot of the system before a transaction, and a failure does not stop it."
readonly CASE_PACKAGES=(oparch-snapshot-trigger-pacman)

case_run() {
    guest_check "a package is installed, and the transaction takes an automatic snapshot" \
        'before=$(ls -A /snapshots/system/automatic | wc -l) \
            && pacman -S --noconfirm oparch-snapshot-list > /root/pacman.out 2>&1 \
            && test "$(ls -A /snapshots/system/automatic | wc -l)" = $((before + 1))' 600 || return 1

    guest_check "the snapshot's path is in pacman's output, in its log and in the journal" \
        'taken=/snapshots/system/automatic/$(ls -A /snapshots/system/automatic | sort | tail -n 1) \
            && grep -qF "$taken" /root/pacman.out \
            && grep -qF "$taken" /var/log/pacman.log \
            && journalctl -t oparch-snapshot-create -o cat | grep -qF "$taken"' || return 1

    guest_check "the snapshots are made read-only, so the next one cannot be taken" \
        'btrfs property set -ts /snapshots ro true' || return 1

    guest_check "a package is still installed, and pacman reports the snapshot that was not taken" \
        'pacman -S --noconfirm oparch-work-context-list > /root/pacman.out 2>&1; \
            pacman -Q oparch-work-context-list && grep -q "error: " /root/pacman.out' 600 || return 1

    guest_check "the journal has the failure under oparch-snapshot-create" \
        'journalctl -t oparch-snapshot-create -o cat | grep -q "^error: "' || return 1

    guest_check "the snapshots are writable again" \
        'btrfs property set -ts /snapshots ro false'
}
