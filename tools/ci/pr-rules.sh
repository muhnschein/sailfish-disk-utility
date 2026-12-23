#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

types='feat|fix|perf|refactor|test|docs|ci|build|chore'

check() {
    local tree=$1 title number kind file app=0 changelog=0 entry=0 status=0
    title=$(printenv TITLE || true)
    number=$(printenv NUMBER || true)

    if [[ ! "$number" =~ ^[0-9]+$ ]]; then
        echo "pr-rules: NUMBER is not a PR number: $number"
        return 1
    fi
    if [[ "$title" =~ ^($types)(\([^()]+\))?:\ [^[:space:]] ]]; then
        kind=${BASH_REMATCH[1]}
    else
        echo "pr-rules: title is not \"type(scope): outcome\" with type one of ${types//|/, }: $title"
        return 1
    fi

    while IFS= read -r file; do
        case "$file" in
        qml/* | crates/*/src/* | translations/* | icons/* | *.desktop) app=1 ;;
        "changelog.d/$number.md") entry=1 ;;
        CHANGELOG.md) changelog=1 ;;
        *) ;;
        esac
    done

    [[ "$entry" -eq 1 && -f "$tree/changelog.d/$number.md" ]] || entry=0
    if [[ "$kind" =~ ^(feat|fix|perf)$ && "$app" -eq 1 && "$entry" -eq 0 ]]; then
        echo "pr-rules: a $kind that changes the app needs a new changelog.d/$number.md (AGENTS.md "Comments and docs"). Nothing a user sees changed? Then the title's type is refactor, test or chore."
        status=1
    fi

    if [[ "$changelog" -eq 1 && ! "$title" =~ ^chore\(release\): ]]; then
        echo "pr-rules: CHANGELOG.md changes only in a release (chore(release): ...). An entry goes in changelog.d/$number.md."
        status=1
    fi
    return "$status"
}

if [[ "${1:-}" = --check ]]; then
    check "$2"
    exit $?
fi

files=$(git -c core.quotePath=false diff --no-renames --name-only HEAD^1 HEAD)
root=$(git rev-parse --show-toplevel)
check "$root" <<<"$files"
