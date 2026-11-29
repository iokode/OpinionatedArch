#!/usr/bin/env bash
#
# Every run the documents refuse, refused with its status and its message, by
# each of the three tools. Afterwards the machine has no snapshot, no label and
# no boot table.

readonly CASE_TITLE="oparch-snapshot-create, oparch-snapshot-list and oparch-snapshot-remove refuse what they cannot do, and change nothing."
readonly CASE_PACKAGES=(oparch-snapshot-create oparch-snapshot-list oparch-snapshot-remove)

case_run() {
    harness_refuses "oparch-snapshot-create refuses a user other than root" 1 \
        "error: oparch-snapshot-create must be run as root" \
        'runuser -u personal -- oparch-snapshot-create system --justification "a reason"' || return 1

    harness_refuses "oparch-snapshot-create refuses neither --justification nor --automatic" 2 \
        "error: oparch-snapshot-create takes exactly one of --justification and --automatic" \
        'oparch-snapshot-create system' || return 1

    harness_refuses "oparch-snapshot-create refuses both" 2 \
        "error: oparch-snapshot-create takes exactly one of --justification and --automatic" \
        'oparch-snapshot-create system --automatic --justification "a reason"' || return 1

    harness_refuses "oparch-snapshot-create refuses a work context with the system scope" 2 \
        "error: the system scope takes no work context" \
        'oparch-snapshot-create system personal --automatic' || return 1

    harness_refuses "oparch-snapshot-create refuses an unknown scope" 2 \
        "error: unknown scope 'dotfiles': the scope is system or home" \
        'oparch-snapshot-create dotfiles --automatic' || return 1

    harness_refuses "oparch-snapshot-create refuses an unknown option" 2 \
        "error: unknown option '--manual'" \
        'oparch-snapshot-create system --manual' || return 1

    harness_refuses "oparch-snapshot-create refuses a justification made only of whitespace" 1 \
        "error: a manual snapshot needs a justification, and this one is empty" \
        'oparch-snapshot-create system --justification "   "' || return 1

    harness_refuses "oparch-snapshot-list refuses a work context without --scope home" 2 \
        "error: --work-context is taken only with --scope home" \
        'oparch-snapshot-list --work-context personal' || return 1

    harness_refuses "oparch-snapshot-list refuses a moment with a zone" 2 \
        "is not a date and time in UTC written YYYY-MM-DDTHH:MM:SS, with no zone" \
        'oparch-snapshot-list --since 2026-09-14T10:00:00Z' || return 1

    harness_refuses "oparch-snapshot-remove refuses a user other than root" 1 \
        "error: oparch-snapshot-remove must be run as root" \
        'runuser -u personal -- oparch-snapshot-remove /snapshots/system/manual/@1' || return 1

    harness_refuses "oparch-snapshot-remove refuses a command line without a snapshot" 2 \
        "error: oparch-snapshot-remove takes one argument, the path of the snapshot as oparch-snapshot-list prints it" \
        'oparch-snapshot-remove' || return 1

    harness_refuses "oparch-snapshot-remove refuses a path that is not a snapshot's" 1 \
        "error: '/home/personal' is not the path of a snapshot under /snapshots" \
        'oparch-snapshot-remove /home/personal' || return 1

    guest_check "the machine has no snapshot, no label and no boot table" \
        'test -z "$(oparch-snapshot-list)" && ! test -e /snapshots/labels.json \
            && ! test -e /snapshots/boot/table && test -d /home/personal'
}
