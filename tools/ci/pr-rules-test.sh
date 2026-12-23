#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -u

root=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd)
script="$root/tools/ci/pr-rules.sh"

if [[ ! -x "$script" ]]; then
    echo "selftest: FAIL $script is missing or not executable" >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/with/changelog.d" "$work/without/changelog.d"
printf -- '- Entry.\n' >"$work/with/changelog.d/7.md"
printf -- '- Entry.\n' >"$work/without/changelog.d/8.md"

status=0
cases=0

rules() {
    local want=$1 why=$2 title=$3 tree=$4 files=$5 word=${6:-} got code=pass
    cases=$((cases + 1))
    got=$(TITLE=$title NUMBER=7 "$script" --check "$work/$tree" <<<"$files" 2>&1) || code=fail
    if [[ "$code" != "$want" ]]; then
        echo "selftest: FAIL $why -- $code, wanted $want: $got" >&2
        status=1
    elif [[ -n "$word" && "$got" != *"$word"* ]]; then
        echo "selftest: FAIL $why -- message lacks \"$word\": $got" >&2
        status=1
    else
        echo "selftest: ok   $why"
    fi
    return 0
}

app=$'crates/disk-core/src/format.rs\ncrates/disk-core/tests/format.rs'
fix="fix(format): a label keeps its accents"

rules pass "a fix with its entry" "$fix" with "$app"$'\nchangelog.d/7.md'
rules fail "a fix to the app without an entry" "$fix" without "$app" changelog.d/7.md
rules fail "an entry left by an older wrong guess, not this PR's" "$fix" with "$app" changelog.d/7.md
rules fail "another PR's entry in the diff beside an older wrong guess" "$fix" with "$app"$'\nchangelog.d/8.md' changelog.d/7.md
rules fail "an entry this PR deletes" "$fix" without "$app"$'\nchangelog.d/7.md' changelog.d/7.md
rules fail "a feature in QML without an entry" "feat(drives): pull to refresh" without "qml/pages/DrivesPage.qml" changelog.d/7.md
rules fail "a speed-up in another crate without an entry" "perf(helper): starts twice as fast" without "crates/disk-helper/src/main.rs" changelog.d/7.md
rules fail "a reworded translation without an entry" "fix(translations): German says Laufwerk" without "translations/disk-de.ts" changelog.d/7.md
rules fail "a new launcher icon without an entry" "feat(icon): rounder" without "icons/172x172/disk.png" changelog.d/7.md
rules fail "a desktop entry change without an entry" "fix(launcher): the name fits" without "disk.desktop" changelog.d/7.md
rules pass "a fix to CI alone needs none" "fix(ci): leak check frees the tool cache" without $'tools/ci/changes.sh\n.github/workflows/scheduled.yml'
rules pass "a fix to tests alone needs none" "fix(format): race test waits for the model" without "crates/disk-core/tests/race.rs"
rules pass "a refactor of the app needs none" "refactor(format): job split in two" without "$app"
rules pass "a test PR touching a test hook in the app needs none" "test(format): random plug orders" without "$app"
rules pass "a merge train carries others' entries" "chore: merge train for the format page fixes" without "$app"$'\nchangelog.d/8.md'
rules pass "a title without scope" "docs: README says how to build" without "README.md"
rules pass "Dependabot's actions title" "ci: bump actions/checkout from 7.0.0 to 7.0.1" without ".github/workflows/ci.yml"

shape="type(scope): outcome"
rules fail "a title with no type" "A label keeps its accents" with "$app" "$shape"
rules fail "a type AGENTS.md does not list" "feature(format): labels" with "$app" "$shape"
rules fail "a title with nothing after the colon" "fix(format): " with "$app" "$shape"
rules fail "an empty scope" "fix(): a label keeps its accents" with "$app" "$shape"
rules fail "a capitalised type" "Fix(format): a label keeps its accents" with "$app" "$shape"
rules fail "an empty title" "" with "$app" "$shape"
rules fail "a type not at the start" "WIP fix(format): a label keeps its accents" with "$app" "$shape"

rules fail "CHANGELOG.md edited by a fix" "$fix" with $'CHANGELOG.md\nchangelog.d/7.md\ncrates/disk-core/src/format.rs' "only in a release"
rules fail "CHANGELOG.md edited by a chore that is no release" "chore: merge train" with "CHANGELOG.md" "only in a release"
rules pass "CHANGELOG.md edited by a release" "chore(release): 2.6.0" with $'CHANGELOG.md\nREADME.md'
rules pass "a file only named like it" "docs: notes" with "store/CHANGELOG.md"

unset_() {
    local why=$1 got
    cases=$((cases + 1))
    if got=$(env -u "$2" "$script" --check "$work/with" <<<"README.md" 2>&1); then
        echo "selftest: FAIL $why -- passed: $got" >&2
        status=1
    else
        echo "selftest: ok   $why"
    fi
    return 0
}
TITLE="docs: notes" NUMBER=7 unset_ "no title given" TITLE
TITLE="docs: notes" NUMBER=7 unset_ "no number given" NUMBER

# Whole script on real merge commits: the PR's side alone is judged. Own git
# config only: a signing or hook setting of the machine's fails the commits.
git_() {
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
        git -C "$work/repo" -c user.name=t -c user.email=t@t "$@" >/dev/null
    return $?
}

# merged <pass|fail> <why> <shell changing the PR's side, run in the repo>
merged() {
    local want=$1 why=$2 change=$3 got code=pass
    cases=$((cases + 1))
    rm -rf "$work/repo" && mkdir -p "$work/repo/qml" "$work/repo/changelog.d"
    echo a >"$work/repo/README.md"
    echo a >"$work/repo/qml/Page.qml"
    # Second page: a merge reads an emptied qml/ as renamed, a conflict.
    echo a >"$work/repo/qml/Keep.qml"
    if ! { git_ init -q && git_ checkout -q -b base && git_ add . && git_ commit -qm base &&
        git_ checkout -q -b pr && (cd "$work/repo" && eval "$change") && git_ add -A && git_ commit -qm pr &&
        git_ checkout -q base && echo b >"$work/repo/qml/Other.qml" && git_ add . && git_ commit -qm other &&
        git_ merge -q --no-ff -m merge pr; }; then
        echo "selftest: FAIL $why -- could not build the merge commit" >&2
        status=1
        return 0
    fi
    got=$(cd "$work/repo" && TITLE="fix(format): page" NUMBER=7 "$script" 2>&1) || code=fail
    if [[ "$code" = "$want" ]]; then
        echo "selftest: ok   $why"
    else
        echo "selftest: FAIL $why -- $code, wanted $want: $got" >&2
        status=1
    fi
    return 0
}

entry="printf -- '- Entry.\n' >changelog.d/7.md"
merged pass "the base's page is not the PR's change" "echo b >README.md"
merged fail "the PR's page, no entry" "echo b >qml/Page.qml"
merged pass "the PR's page with its entry" "echo b >qml/Page.qml; $entry"
merged fail "a page with a name git would quote" "echo b >qml/Päge.qml"
merged fail "a page renamed out of the app" "mkdir notes && git mv qml/Page.qml notes/page.md"

if [[ "$status" -eq 0 ]]; then
    echo "selftest: $cases cases passed"
fi
exit "$status"
