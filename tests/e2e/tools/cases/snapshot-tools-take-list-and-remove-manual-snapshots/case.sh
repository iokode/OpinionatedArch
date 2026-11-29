#!/usr/bin/env bash
#
# The life of the snapshots of a machine through the three tools. Two manual
# system snapshots take one set of boot artifacts between them, named by the
# hash of its manifest, with a line each in the boot table and a label each; a
# manual and an automatic snapshot of a work context's home, the automatic one
# named by its UID. oparch-snapshot-list, run by a work context, lists them
# earliest first and narrows them. oparch-snapshot-remove removes each with its
# line and its label, and the set once no line points at it.

readonly CASE_TITLE="oparch-snapshot-create takes snapshots, oparch-snapshot-list lists them and oparch-snapshot-remove removes them, with their boot artifacts and labels."
readonly CASE_PACKAGES=(oparch-snapshot-create oparch-snapshot-list oparch-snapshot-remove)

case_run() {
    guest_check "a manual system snapshot is taken" \
        'first=$(oparch-snapshot-create system --justification "before the test") \
            && [[ $first =~ ^/snapshots/system/manual/@[0-9]+$ ]] \
            && btrfs subvolume show "$first" >/dev/null' || return 1

    # A snapshot is named after the second it is taken in, and two in the same
    # scope and the same second would be one name.
    guest_check "a second one is taken, with a justification of two lines that starts with dashes" \
        'sleep 1 && second=$(oparch-snapshot-create system --justification "$(printf -- "--first line\nsecond line")") \
            && btrfs subvolume show "$second" >/dev/null' || return 1

    guest_check "each has its label" \
        'grep -qF "\"${first#/snapshots/}\":\"before the test\"" /snapshots/labels.json \
            && grep -qF "\"${second#/snapshots/}\":\"--first line\\nsecond line\"" /snapshots/labels.json' || return 1

    # The manifest as Boot Artifacts Table Format writes it: a line per regular
    # file under /boot, its hash, two spaces and its path, ordered by the path.
    guest_check "both have a line in the boot table, naming the set the manifest of /boot hashes to" \
        'set=$(cd /boot && find . -type f -printf "%P\n" | LC_ALL=C sort \
                | while read -r f; do printf "%s  %s\n" "$(sha256sum < "$f" | cut -d" " -f1)" "$f"; done \
                | sha256sum | cut -d" " -f1) \
            && grep -qx "${first#/snapshots/} $set" /snapshots/boot/table \
            && grep -qx "${second#/snapshots/} $set" /snapshots/boot/table \
            && test -f /snapshots/boot/$set/OpinionatedArch/vmlinuz-linux \
            && test "$(find /snapshots/boot -mindepth 1 -maxdepth 1 -type d | wc -l)" = 1' || return 1

    guest_check "a manual snapshot of the work context's home is taken by its name" \
        'home=$(oparch-snapshot-create home personal --justification "before the move") \
            && [[ $home =~ ^/snapshots/home/personal/manual/@[0-9]+$ ]] \
            && grep -qF "\"${home#/snapshots/}\":\"before the move\"" /snapshots/labels.json' || return 1

    guest_check "an automatic snapshot of the work context's home is taken by its UID" \
        'automatic=$(oparch-snapshot-create home "$(id -u personal)" --automatic) \
            && [[ $automatic =~ ^/snapshots/home/personal/automatic/@[0-9]+$ ]] \
            && ! grep -qF "${automatic#/snapshots/}" /snapshots/labels.json' || return 1

    guest_check "oparch-snapshot-list, run by a work context, lists them all, earliest first" \
        'listed=$(runuser -u personal -- oparch-snapshot-list) \
            && test "$(printf "%s\n" "$listed" | cut -f2 | grep -c .)" = 4 \
            && test "$(printf "%s\n" "$listed" | head -n 1)" = "$(printf "system\t%s" "$first")" \
            && printf "%s\n" "$listed" | grep -qxF "$(printf "personal\t%s" "$home")" \
            && printf "%s\n" "$listed" | grep -qxF "$(printf "personal\t%s" "$automatic")"' || return 1

    guest_check "the list narrows to a scope, a work context and a moment" \
        'test "$(oparch-snapshot-list --scope system | cut -f1 | sort -u)" = system \
            && test "$(oparch-snapshot-list --scope home --work-context personal | cut -f1 | sort -u)" = personal \
            && test -z "$(oparch-snapshot-list --since 2100-01-01T00:00:00)" \
            && test "$(oparch-snapshot-list --until 2100-01-01T00:00:00 | wc -l)" = 4' || return 1

    guest_check "removing the first system snapshot removes its line and its label, and keeps the set the second points at" \
        'oparch-snapshot-remove "$first" && ! test -e "$first" \
            && ! grep -q "^${first#/snapshots/} " /snapshots/boot/table \
            && ! grep -qF "${first#/snapshots/}" /snapshots/labels.json \
            && test -d /snapshots/boot/$set' || return 1

    guest_check "removing the second removes the set no line points at any more" \
        'oparch-snapshot-remove "$second" && ! test -e "$second" \
            && ! test -e /snapshots/boot/$set && ! grep -q . /snapshots/boot/table' || return 1

    guest_check "removing the home snapshots removes them and the label" \
        'oparch-snapshot-remove "$home" && oparch-snapshot-remove "$automatic" \
            && ! test -e "$home" && ! test -e "$automatic" \
            && ! grep -qF "${home#/snapshots/}" /snapshots/labels.json \
            && test -z "$(oparch-snapshot-list)"'
}
