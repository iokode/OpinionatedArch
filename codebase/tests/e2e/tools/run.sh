#!/usr/bin/env bash
#
# Runs the end-to-end cases of the tools, as specified in
# docs/development/010-tool-end-to-end-testing.md.
#
# Takes no image: what is tried is the working tree's packages, so the image
# they are installed from is the debug image, built from this working tree
# every run by codebase/archiso/debug/build.sh. After the options, the cases to run;
# without any, every case there is.
#
#     codebase/tests/e2e/tools/run.sh
#     codebase/tests/e2e/tools/run.sh <case> ...
#
# It exits non-zero when the machine could not be installed or any case failed.

set -euo pipefail

readonly HERE="$(cd "$(dirname "$0")" && pwd)"
readonly ROOT="$(cd "$HERE/../../.." && pwd)"
readonly CASES="$HERE/cases"

. "$HERE/harness.sh"

usage() {
    printf 'Usage: %s [--transcripts <directory>] [case ...]\n' "$0" >&2
}

# Where the guests' consoles are written, which is where a failed case is read
# from. A run that is not told picks a directory of its own and says which.
transcripts=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --transcripts)
            transcripts="${2:-}"
            if [ -z "$transcripts" ]; then
                usage
                exit 2
            fi
            shift 2
            ;;
        -*)
            usage
            exit 2
            ;;
        *)
            break
            ;;
    esac
done

selected=("$@")
if [ "${#selected[@]}" -eq 0 ]; then
    for directory in "$CASES"/*/; do
        [ -d "$directory" ] || continue
        selected+=("$(basename "$directory")")
    done
fi

# A run with nothing to run has nothing to say, and installing a machine for it
# would be an hour spent proving nothing; it is refused before anything is
# built.
if [ "${#selected[@]}" -eq 0 ]; then
    printf 'There is no case in %s\n' "$CASES" >&2
    exit 2
fi

# A name that is not a case is a mistake in the command, and it is answered
# before anything is built rather than after the cases before it have run.
for name in "${selected[@]}"; do
    if [ ! -f "$CASES/$name/case.sh" ]; then
        printf 'There is no case named %s in %s\n' "$name" "$CASES" >&2
        exit 2
    fi
done

if [ -n "$transcripts" ]; then
    mkdir -p "$transcripts"
    work="$(cd "$transcripts" && pwd)"
else
    work="$(mktemp -d --tmpdir oparch-e2e-tools-XXXXXXXX)"
fi

printf 'Transcripts: %s\n\n' "$work" >&2

# The image and the machine are gigabytes and say nothing once the run is over,
# whichever way it ends. The transcripts stay.
remove_machine() {
    rm -rf "$work/image" "$work/machine/disk.qcow2" "$work/machine/firmware-vars.fd"
}
trap remove_machine EXIT

printf '==> Building the debug image from the working tree\n' >&2
"$ROOT/archiso/debug/build.sh" "$work/image"
image="$(ls "$work/image"/*.iso)"

printf '==> Installing the machine the cases run on\n' >&2
if ! harness_install_machine "$image" "$work/machine"; then
    printf '\nThe machine could not be installed, so no case ran. Its transcript is %s\n' \
        "$work/machine/medium.log" >&2
    exit 1
fi

passed=()
failed=()

for name in "${selected[@]}"; do
    # The title is read from the case rather than from the directory's name,
    # because the sentence naming a case is what the case declares.
    title="$( . "$CASES/$name/case.sh"; printf '%s' "$CASE_TITLE" )"
    printf '==> %s: %s\n' "$name" "$title" >&2

    # Each case runs in a subshell, so what one declares is gone before the
    # next one declares its own. `set -e` is suppressed for everything a
    # command whose status is captured this way does, which is why the harness
    # checks every step of a case itself and answers with a status.
    status=0
    ( harness_run_case "$CASES/$name" "$work/$name" "$work/machine" ) || status=$?

    if [ "$status" -eq 0 ]; then
        passed+=("$name")
    else
        failed+=("$name")
    fi
done

printf '\n'
for name in "${passed[@]}"; do
    printf 'passed  %s\n' "$name"
done
for name in "${failed[@]}"; do
    printf 'FAILED  %s\n' "$name"
done
printf '\n%d passed, %d failed. Transcripts are in %s\n' \
    "${#passed[@]}" "${#failed[@]}" "$work"

if [ "${#failed[@]}" -gt 0 ]; then
    exit 1
fi
