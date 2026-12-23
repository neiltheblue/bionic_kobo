#!/usr/bin/env bash
set -euo pipefail

if [ $# -ne 1 ]; then
    echo "Usage: $0 <version> (e.g. $0 0.2.0 or $0 v0.2.0)"
    exit 1
fi

RAW_VER="$1"
VERSION="${RAW_VER#v}"
TAG="v${VERSION}"

if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
    echo "Error: Invalid semantic version '$RAW_VER'. Expected format: 0.2.0 or v0.2.0"
    exit 1
fi

SCRIPT_DIR="$(cd -P -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
META_FILE="$SCRIPT_DIR/bionicreader.koplugin/_meta.lua"

if [ ! -f "$META_FILE" ]; then
    echo "Error: Could not find '$META_FILE'."
    exit 1
fi

if [ -n "$(git status --porcelain)" ]; then
    echo "Error: Working tree has uncommitted changes. Please commit or stash them first."
    exit 1
fi

if git rev-parse "$TAG" >/dev/null 2>&1; then
    echo "Error: Tag '$TAG' already exists."
    exit 1
fi

sed -i.bak -E "s/(version[[:space:]]*=[[:space:]]*\")[^\"]+(\")/\1${VERSION}\2/" "$META_FILE"
rm -f "${META_FILE}.bak"

echo "Updated $META_FILE to version $VERSION"

git add "$META_FILE"
git commit -m "Bump version to $TAG"
git tag -a "$TAG" -m "Release $TAG"
git push origin HEAD --tags

echo "Released $TAG successfully! GitHub Actions will now package bionicreader.koplugin.zip."
