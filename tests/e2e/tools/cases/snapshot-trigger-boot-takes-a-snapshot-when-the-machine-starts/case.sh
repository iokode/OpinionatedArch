#!/usr/bin/env bash
#
# The boot trigger installed, the machine started again: its unit has run
# oparch-snapshot-create and succeeded, and the system has one automatic
# snapshot more than it had, with its line in the boot table.

readonly CASE_TITLE="oparch-snapshot-trigger-boot takes an automatic snapshot of the system when the machine starts."
readonly CASE_PACKAGES=(oparch-snapshot-trigger-boot)

readonly UNIT=oparch-snapshot-automatic-system.service

case_run() {
    guest_check "the system has no automatic snapshot before the machine starts again" \
        'test -z "$(ls -A /snapshots/system/automatic)"' || return 1

    harness_restart "$(machine_secret_in "$HARNESS_CONFIG")" || return 1

    # The login can come before the unit is done, and nothing about either
    # waits for the other.
    guest_check "the unit has run" \
        "timeout 300 sh -c 'until test \"\$(systemctl show -p ExecMainExitTimestampMonotonic --value $UNIT)\" != 0; do sleep 1; done'" 330 || return 1

    guest_check "the unit succeeded" \
        "test \"\$(systemctl show -p Result --value $UNIT)\" = success \
            && test \"\$(systemctl show -p ExecMainStatus --value $UNIT)\" = 0" || return 1

    guest_check "the system has one automatic snapshot, with its line in the boot table" \
        'test "$(ls -A /snapshots/system/automatic | wc -l)" = 1 \
            && grep -q "^system/automatic/$(ls -A /snapshots/system/automatic) " /snapshots/boot/table'
}
