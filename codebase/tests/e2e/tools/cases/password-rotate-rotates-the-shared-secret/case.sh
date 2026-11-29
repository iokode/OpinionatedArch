#!/usr/bin/env bash
#
# The rotation, on a machine with two members of work-contexts: afterwards the
# container opens with the new secret and not with the old one, both members
# have the new password, and the machine, started again, asks for the new
# secret and lets a work context in with it.

readonly CASE_TITLE="oparch-password-rotate changes the secret of the encrypted container and of every work context."
readonly CASE_PACKAGES=(oparch-password-rotate)

readonly CONTAINER=/dev/disk/by-partlabel/OpinionatedArch
readonly NEW_SECRET="rotated end to end"

case_run() {
    local old
    old="$(machine_secret_in "$HARNESS_CONFIG")"

    guest_check "a second member of work-contexts has the shared secret" \
        "useradd -G work-contexts second && printf '%s\n' 'second:$old' | chpasswd" || return 1

    guest_check "the tool rotates the secret" \
        "oparch-password-rotate --old-password '$old' --new-password '$NEW_SECRET'" || return 1

    guest_check "the container opens with the new secret" \
        "printf '%s' '$NEW_SECRET' | cryptsetup open --test-passphrase $CONTAINER" || return 1

    guest_check "the container no longer opens with the old secret" \
        "! printf '%s' '$old' | cryptsetup open --test-passphrase $CONTAINER" || return 1

    # unix_chkpwd reads a password up to the NUL that ends it, and answers
    # whether it is the account's.
    guest_check "every member of work-contexts has the new password" \
        "( for u in personal second; do \
            printf '%s\0' '$NEW_SECRET' | unix_chkpwd \$u nullok || exit 1; \
        done )" || return 1

    harness_restart "$NEW_SECRET"
}
