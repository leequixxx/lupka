#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_dir="${LUPKA_APP_DIR:-$repo_root/target/macos/Lupka.app}"
executable="$app_dir/Contents/MacOS/lupka"

bundle_identifier="$(plutil -extract CFBundleIdentifier raw -o - "$app_dir/Contents/Info.plist")"
if [[ "$bundle_identifier" != "io.lupka.app" ]]; then
    printf 'Unexpected bundle identifier: %s\n' "$bundle_identifier" >&2
    exit 1
fi

codesign --verify --deep --strict "$app_dir"
if otool -l "$executable" | grep -F "path $repo_root" >/dev/null; then
    printf 'The packaged executable retains a checkout-specific load command.\n' >&2
    exit 1
fi

smoke_dir="$(mktemp -d "${TMPDIR:-/tmp}/lupka-app-smoke.XXXXXX")"
relocated_executable="$smoke_dir/Lupka.app/Contents/MacOS/lupka"
stdout_log="$smoke_dir/stdout.log"
stderr_log="$smoke_dir/stderr.log"
pid=""
cleanup() {
    if [[ -n "$pid" ]]; then
        kill -TERM "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    rm -rf "$smoke_dir"
}
trap cleanup EXIT

ditto "$app_dir" "$smoke_dir/Lupka.app"
for language in en ru uk be pl es; do
    plutil -lint "$smoke_dir/Lupka.app/Contents/Resources/$language.lproj/Localizable.strings" >/dev/null
done
LUPKA_DISABLE_ONBOARDING=1 "$relocated_executable" >"$stdout_log" 2>"$stderr_log" &
pid=$!

started=false
for _ in {1..100}; do
    if grep -Fq 'Lupka is running.' "$stdout_log"; then
        started=true
        break
    fi
    if ! kill -0 "$pid" 2>/dev/null; then
        break
    fi
    sleep 0.1
done

if [[ "$started" != true ]]; then
    printf 'The relocated app did not start.\n' >&2
    cat "$stderr_log" >&2
    exit 1
fi

kill -TERM "$pid"
wait "$pid" 2>/dev/null || true
pid=""
printf 'Standalone app smoke test passed.\n'
