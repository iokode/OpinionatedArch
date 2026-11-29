#!/usr/bin/env bash
#
# A rotation that stops after the container: a member of work-contexts that has
# no account makes chpasswd fail once the container already has the new
# secret. The error says so, and running the tool again with the new secret as
# both options, once the member is gone, finishes the rotation.

readonly CASE_TITLE="A rotation oparch-password-rotate could not finish is finished by running it again with the new secret."
readonly CASE_PACKAGES=(oparch-password-rotate)

readonly CONTAINER=/dev/disk/by-partlabel/OpinionatedArch
readonly NEW_SECRET="rotated end to end"

case_run() {
    local old
    old="$(machine_secret_in "$HARNESS_CONFIG")"

    # Listed after the work context, so the work context is given the new
    # password before the member that has no account stops the rotation.
    guest_check "work-contexts lists a member that has no account" \
        "sed -i '/^work-contexts:/s/\$/,ghost/' /etc/group && getent group work-contexts | grep -q ',ghost\$'" || return 1

    harness_refuses "the rotation stops at the member, saying the container already has the new secret" 1 \
        "error: setting the password of ghost failed with exit code 1. The encrypted container already has the new secret." \
        "oparch-password-rotate --old-password '$old' --new-password '$NEW_SECRET'" || return 1

    guest_check "the container already opens with the new secret" \
        "printf '%s' '$NEW_SECRET' | cryptsetup open --test-passphrase $CONTAINER" || return 1

    guest_check "the member is no longer listed" \
        "sed -i '/^work-contexts:/s/,ghost\$//' /etc/group && ! getent group work-contexts | grep -q ghost" || return 1

    guest_check "running again with the new secret as both finishes the rotation" \
        "oparch-password-rotate --old-password '$NEW_SECRET' --new-password '$NEW_SECRET'" || return 1

    guest_check "the work context has the new password" \
        "printf '%s\0' '$NEW_SECRET' | unix_chkpwd personal nullok" || return 1

    harness_restart "$NEW_SECRET"
}
