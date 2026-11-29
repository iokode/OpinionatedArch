#!/usr/bin/env bash
#
# The retention of Snapshots: sixty-one automatic snapshots of a work context's
# home, a second apart, leave the latest sixty, and the earliest is the one
# that went. A manual snapshot of the same home, taken first, is never purged.

readonly CASE_TITLE="oparch-snapshot-create --automatic keeps the latest sixty automatic snapshots of a scope, and no manual one is purged."
readonly CASE_PACKAGES=(oparch-snapshot-create oparch-snapshot-list)

case_run() {
    guest_check "a manual snapshot of the home is taken first" \
        'manual=$(oparch-snapshot-create home personal --justification "never purged") && sleep 1' || return 1

    guest_check "sixty-one automatic snapshots are taken, a second apart" \
        'taken=() && for i in $(seq 61); do \
            taken+=("$(oparch-snapshot-create home personal --automatic)") || break; sleep 1; \
        done && test "${#taken[@]}" = 61' 900 || return 1

    guest_check "the latest sixty are kept, and the earliest is gone" \
        'test "$(oparch-snapshot-list --scope home --work-context personal | grep -c /automatic/)" = 60 \
            && ! test -e "${taken[0]}" && test -e "${taken[1]}" && test -e "${taken[60]}"' || return 1

    guest_check "the manual snapshot is still there" \
        'btrfs subvolume show "$manual" >/dev/null'
}
