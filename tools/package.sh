#!/usr/bin/env bash
# Builds dist/Raccoon-<version>.zip. Runs unit and smoke tests first.
#   tools/package.sh [version]     (default: the version in CHANGELOG.md)
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"

version="${1:-$(grep -m1 -oE '^## [0-9]+\.[0-9]+\.[0-9]+' CHANGELOG.md | cut -c4-)}"
[[ -n "$version" ]] || { echo "No version given and none found in CHANGELOG.md" >&2; exit 1; }

lua5.1 tests/run.lua
lua5.1 tests/smoke.lua > /dev/null && echo "smoke OK"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
dest="$stage/Raccoon"
mkdir -p "$dest"

sed "s/@project-version@/$version/" Raccoon.toc > "$dest/Raccoon.toc"
grep -E '\.lua$' Raccoon.toc | while read -r file; do
    rel="${file//\\//}"
    mkdir -p "$dest/$(dirname "$rel")"
    cp "$rel" "$dest/$rel"
done
cp LICENSE "$dest/"
cp -r Media "$dest/"

mkdir -p dist
zip_path="dist/Raccoon-$version.zip"
rm -f "$zip_path"
python3 - "$stage" "$repo/$zip_path" <<'PY'
import os, sys, zipfile
stage, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(os.path.join(stage, "Raccoon")):
        dirs.sort()
        rel = os.path.relpath(root, stage)
        z.write(root, rel + "/")
        for name in sorted(files):
            z.write(os.path.join(root, name), os.path.join(rel, name))
PY
echo "Built $zip_path"
python3 -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1]); print(len(z.namelist()), 'entries')" "$zip_path"
