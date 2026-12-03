#!/bin/sh
set -eu

case "${ZAIRE_MODE:-normal}" in
    normal|commit) generation_mode=normal ;;
    release) generation_mode=release ;;
    *) echo 'Zaire mode must be normal or release.' >&2; exit 2 ;;
esac

action_dir=${ZAIRE_ACTION_PATH:-${GITHUB_ACTION_PATH:-${FORGEJO_ACTION_PATH:-}}}
if [ -z "$action_dir" ]; then
    echo 'Missing action directory.' >&2
    exit 2
fi
workspace_dir=${GITHUB_WORKSPACE:-${FORGEJO_WORKSPACE:-$PWD}}
case "${ZAIRE_WORKING_DIRECTORY:-.}" in
    /*) project_dir=$ZAIRE_WORKING_DIRECTORY ;;
    *) project_dir=$workspace_dir/${ZAIRE_WORKING_DIRECTORY:-.} ;;
esac
if [ ! -d "$project_dir" ]; then
    echo "Project directory does not exist: $project_dir" >&2
    exit 2
fi
build_dir=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/zaire.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT HUP INT TERM

zig_executable=${ZAIRE_ZIG:-zig}
if [ -n "${ZAIRE_ZIG_VERSION:-}" ]; then
    case "$ZAIRE_ZIG_VERSION" in
        *[!A-Za-z0-9.+_-]*) echo 'Invalid Zig version.' >&2; exit 2 ;;
    esac
    case "$(uname -m)" in
        x86_64|amd64) zig_arch=x86_64 ;;
        aarch64|arm64) zig_arch=aarch64 ;;
        *) echo 'Automatic Zig setup supports x86_64 and aarch64 runners.' >&2; exit 2 ;;
    esac
    case "$(uname -s)" in
        Linux) zig_os=linux ;;
        Darwin) zig_os=macos ;;
        *) echo 'Automatic Zig setup supports Linux and macOS runners.' >&2; exit 2 ;;
    esac
    zig_archive=zig-$zig_arch-$zig_os-$ZAIRE_ZIG_VERSION
    download_base=${ZAIRE_ZIG_DOWNLOAD_BASE:-https://zig.squirl.dev/download}
    curl -fsSL --retry 3 "$download_base/$ZAIRE_ZIG_VERSION/$zig_archive.tar.xz" -o "$build_dir/zig.tar.xz"
    mkdir "$build_dir/zig"
    tar -xJf "$build_dir/zig.tar.xz" -C "$build_dir/zig" --strip-components=1
    zig_executable=$build_dir/zig/zig
fi
actual_zig_version=$("$zig_executable" version)
if [ -n "${ZAIRE_ZIG_VERSION:-}" ] && [ "$actual_zig_version" != "$ZAIRE_ZIG_VERSION" ]; then
    echo "Expected Zig $ZAIRE_ZIG_VERSION, received $actual_zig_version." >&2
    exit 1
fi
printf 'CI is using Zig v%s\n' "$actual_zig_version"
(
    cd "$action_dir"
    "$zig_executable" build --prefix "$build_dir/install" -Doptimize=ReleaseSafe
)
cd "$project_dir"
output_dir=${ZAIRE_OUTPUT_DIRECTORY:-docs}
mkdir -p "$output_dir"
output_dir=$(cd "$output_dir" && pwd)
if [ -n "${ZAIRE_SITE:-}" ]; then
    sh "$action_dir/scripts/restore-versions.sh" "$ZAIRE_SITE" "$output_dir" "$build_dir/restore"
fi
if [ -f "$output_dir/versions.json" ]; then
    jq -r '.versions | unique[]' "$output_dir/versions.json" > "$build_dir/versions.txt"
    while IFS= read -r version; do
        "$build_dir/install/bin/zaire" --refresh-version "$version" --out-dir "$output_dir"
    done < "$build_dir/versions.txt"
fi
"$build_dir/install/bin/zaire" --out-dir "$output_dir"
if [ "$generation_mode" = release ]; then
    "$build_dir/install/bin/zaire" --release --out-dir "$output_dir"
fi
output_file=${GITHUB_OUTPUT:-${FORGEJO_OUTPUT:-}}
if [ -n "$output_file" ]; then
    printf 'directory=%s\n' "$output_dir" >> "$output_file"
fi
