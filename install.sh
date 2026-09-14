#!/usr/bin/env bash
set -euo pipefail

PKG="org.kde.cmatrix"
SRC="$(cd "$(dirname "$0")" && pwd)/$PKG"
TARGET="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/$PKG"

if [[ ! -d "$SRC" ]]; then
    echo "ERROR: package directory not found: $SRC" >&2
    exit 1
fi

mkdir -p "$(dirname "$TARGET")"
rm -rf "$TARGET"
cp -r "$SRC" "$TARGET"

echo "Installed to $TARGET"
echo "Restart the shell to pick it up:"
echo "  kquitapp6 plasmashell 2>/dev/null; plasmashell &  (Plasma 6)"
echo "  kquitapp5 plasmashell 2>/dev/null; plasmashell &  (Plasma 5)"
echo "Then right-click the desktop > Add Widgets > CMatrix."