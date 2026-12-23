#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -P -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$SCRIPT_DIR/bionicreader.koplugin"

if [ ! -d "$PLUGIN_DIR" ]; then
    echo "Error: Could not find '$PLUGIN_DIR'."
    exit 1
fi

KOBO_MOUNT=""
for candidate in "/media/$USER/KOBOeReader" "/run/media/$USER/KOBOeReader" "/media/$USER/eReader" "/run/media/$USER/eReader" "/Volumes/KOBOeReader"; do
    if [ -d "$candidate" ]; then
        KOBO_MOUNT="$candidate"
        break
    fi
done

if [ -z "$KOBO_MOUNT" ] && command -v findmnt >/dev/null 2>&1; then
    KOBO_MOUNT="$(findmnt -nlo TARGET LABEL=KOBOeReader 2>/dev/null || true)"
fi

if [ -z "$KOBO_MOUNT" ] || [ ! -d "$KOBO_MOUNT" ]; then
    echo "Error: Kobo eReader volume not found. Please connect your Kobo via USB and tap Connect."
    exit 1
fi

TARGET_DIR="$KOBO_MOUNT/.adds/koreader/plugins"
if [ ! -d "$KOBO_MOUNT/.adds/koreader" ]; then
    echo "Error: KOReader directory not found at '$KOBO_MOUNT/.adds/koreader'."
    exit 1
fi

mkdir -p "$TARGET_DIR"
rm -rf "$TARGET_DIR/bionicreader.koplugin"
cp -r "$PLUGIN_DIR" "$TARGET_DIR/"

echo "Copied bionicreader.koplugin to $TARGET_DIR/"
sync

if command -v udisksctl >/dev/null 2>&1 && [ -e "/dev/disk/by-label/KOBOeReader" ]; then
    udisksctl unmount -b /dev/disk/by-label/KOBOeReader
elif command -v diskutil >/dev/null 2>&1; then
    diskutil unmount "$KOBO_MOUNT"
else
    umount "$KOBO_MOUNT"
fi

echo "Deployment complete. You can safely unplug your Kobo."
