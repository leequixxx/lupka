#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_dir="$repo_root/target/macos/Lupka.app"

check_not_running() {
    if pgrep -x lupka >/dev/null; then
        printf 'Quit Lupka before opening it with updated provider settings.\n' >&2
        exit 1
    fi
}

check_not_running
if [[ "${1:-}" == "--check" ]]; then
    exit 0
fi

environment_names=(
    LUPKA_OPENAI_AUTH
    LUPKA_OPENAI_BASE_URL
    LUPKA_OPENAI_MODEL
    LUPKA_OPENAI_REASONING_EFFORT
    LUPKA_SOURCE_LANGUAGE
    LUPKA_TARGET_LANGUAGE
    LUPKA_BACKLOG_FILE
    LUPKA_BACKLOG_IMAGES_DIR
)

for name in "${environment_names[@]}"; do
    value="$(printenv "$name" || true)"
    if [[ -n "$value" ]]; then
        launchctl setenv "$name" "$value"
    else
        launchctl unsetenv "$name" >/dev/null 2>&1 || true
    fi
done

open "$app_dir"
