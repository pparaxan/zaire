#!/bin/sh
set -eu
site=${1%/}
output_dir=$2
stage_dir=$3
mkdir -p "$stage_dir"

# Treat only a missing index as a new site.
# Network/server failures mustn't silently discard the published history in the next deployment.
status=$(curl -sSL --retry 3 -o "$stage_dir/versions.json" -w '%{http_code}' "$site/versions.json")
case "$status" in
    404) echo 'No published documentation versions found.'; exit 0 ;;
    200) ;;
    *) echo "Unable to restore versions.json — $status." >&2; exit 1 ;;
esac
jq -e '
    type == "object" and (.latest | type == "string") and
    (.versions | type == "array") and
    all(.versions[]; type == "string" and test("^[A-Za-z0-9][A-Za-z0-9._+-]*$"))
' "$stage_dir/versions.json" > /dev/null
jq -r '.versions | unique[]' "$stage_dir/versions.json" > "$stage_dir/versions.txt"
while IFS= read -r version; do
    printf 'Restoring %s...\n' "$version"
    version_dir=$stage_dir/$version
    mkdir -p "$version_dir"
    curl -fsSL --retry 3 "$site/$version/sources.tar" -o "$version_dir/sources.tar"
done < "$stage_dir/versions.txt"

while IFS= read -r version; do
    mkdir -p "$output_dir/$version"
    cp "$stage_dir/$version/sources.tar" "$output_dir/$version/sources.tar"
done < "$stage_dir/versions.txt"
cp "$stage_dir/versions.json" "$output_dir/versions.json"
