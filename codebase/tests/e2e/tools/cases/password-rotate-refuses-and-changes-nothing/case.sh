#!/usr/bin/env bash
#
# Every run the document refuses, refused with its status and its message: a
# user other than root, a command line that is not the documented one, an
# empty new secret, a new secret with a line break, and an existing secret that
# does not open the container. Afterwards the container still opens with the
# shared secret and the work context still has it as its password.

readonly CASE_TITLE="oparch-password-rotate refuses what it cannot carry out, and changes nothing."
readonly CASE_PACKAGES=(oparch-password-rotate)

readonly CONTAINER=/dev/disk/by-partlabel/OpinionatedArch

case_run() {
    local old
    old="$(machine_secret_in "$HARNESS_CONFIG")"

    harness_refuses "a user other than root is refused" 1 \
        "error: oparch-password-rotate must be run as root" \
        "runuser -u personal -- oparch-password-rotate --old-password '$old' --new-password 'other'" || return 1

    harness_refuses "a command line without the new secret is refused" 2 \
        "error: option '--new-password' is required" \
        "oparch-password-rotate --old-password '$old'" || return 1

    harness_refuses "an empty new secret is refused" 1 \
        "error: the new secret cannot be empty." \
        "oparch-password-rotate --old-password '$old' --new-password ''" || return 1

    harness_refuses "a new secret with a line break is refused" 1 \
        "error: the new secret cannot contain a line break." \
        "oparch-password-rotate --old-password '$old' --new-password \"\$(printf 'one\ntwo')\"" || return 1

    harness_refuses "an existing secret that does not open the container is refused" 1 \
        "error: changing the passphrase of the encrypted container failed" \
        "oparch-password-rotate --old-password 'not the secret' --new-password 'other'" || return 1

    guest_check "the container still opens with the shared secret" \
        "printf '%s' '$old' | cryptsetup open --test-passphrase $CONTAINER" || return 1

    guest_check "the work context still has the shared secret as its password" \
        "printf '%s\0' '$old' | unix_chkpwd personal nullok"
}
