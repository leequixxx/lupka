#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_dir="${LUPKA_APP_DIR:-$repo_root/target/macos/Lupka.app}"
executable="$repo_root/shells/macos/.build/debug/lupka"
core_library="$repo_root/target/debug/liblupka_core.dylib"
identity="${LUPKA_CODESIGN_IDENTITY:--}"

case "$app_dir" in
    "$repo_root/target/macos/Lupka.app" | "$repo_root/target/macos/test/Lupka.app") ;;
    *)
        printf 'LUPKA_APP_DIR must select the app or test app inside target/macos.\n' >&2
        exit 1
        ;;
esac

if [[ ! -x "$executable" || ! -f "$core_library" ]]; then
    printf 'Build the Swift package and Rust core with make build before packaging.\n' >&2
    exit 1
fi

rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Frameworks" "$app_dir/Contents/Resources"
cp -R "$repo_root/shells/macos/.build/debug/Lupka_Lupka.bundle/"*.lproj "$app_dir/Contents/Resources/"
cp "$repo_root/shells/macos/Info.plist" "$app_dir/Contents/Info.plist"
cp "$executable" "$app_dir/Contents/MacOS/lupka"
cp "$core_library" "$app_dir/Contents/Frameworks/liblupka_core.dylib"

install_name_tool -delete_rpath "$repo_root/target/debug" "$app_dir/Contents/MacOS/lupka"

codesign --force --sign "$identity" --timestamp=none \
    "$app_dir/Contents/Frameworks/liblupka_core.dylib"
codesign --force --sign "$identity" --timestamp=none "$app_dir"
codesign --verify --deep --strict --verbose=2 "$app_dir"

printf 'Packaged %s\n' "$app_dir"
