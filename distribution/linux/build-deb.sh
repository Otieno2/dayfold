#!/usr/bin/env bash
set -euo pipefail

BUNDLE_DIR="${1:-build/linux/x64/release/bundle}"
OUTPUT_DIR="${2:-dist}"

if [[ ! -x "$BUNDLE_DIR/dayfold" ]]; then
  echo "Expected Flutter executable not found: $BUNDLE_DIR/dayfold" >&2
  exit 1
fi

BUNDLE_ARCH="${BUNDLE_ARCH:-$(basename "$(dirname "$(dirname "$BUNDLE_DIR")")")}"
case "$BUNDLE_ARCH" in
  x64)
    DEB_ARCH="amd64"
    ;;
  arm64)
    DEB_ARCH="arm64"
    ;;
  *)
    echo "Unsupported Flutter Linux architecture: $BUNDLE_ARCH (expected x64 or arm64)" >&2
    exit 1
    ;;
esac

VERSION="$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)(\+[0-9]+)?$/\1/p' pubspec.yaml | head -n 1)"
if [[ -z "$VERSION" ]]; then
  echo "Could not read semantic version from pubspec.yaml" >&2
  exit 1
fi

PACKAGE_ROOT="$(mktemp -d)"
trap 'rm -rf "$PACKAGE_ROOT"' EXIT

mkdir -p \
  "$PACKAGE_ROOT/DEBIAN" \
  "$PACKAGE_ROOT/opt/dayfold" \
  "$PACKAGE_ROOT/usr/bin" \
  "$PACKAGE_ROOT/usr/share/applications"

cp -a "$BUNDLE_DIR/." "$PACKAGE_ROOT/opt/dayfold/"

cat > "$PACKAGE_ROOT/DEBIAN/control" <<EOF
Package: dayfold
Version: $VERSION
Section: utils
Priority: optional
Architecture: $DEB_ARCH
Maintainer: Dayfold Project <220382154+Otieno2@users.noreply.github.com>
Depends: libgtk-3-0 | libgtk-3-0t64, libsecret-1-0 | libsecret-1-0t64, libstdc++6, libgcc-s1
Description: Private, local-first personal journal
 Dayfold is a cross-platform journal designed around local ownership,
 privacy, encrypted storage and optional user-controlled cloud backup.
EOF

cat > "$PACKAGE_ROOT/usr/bin/dayfold" <<'EOF'
#!/bin/sh
exec /opt/dayfold/dayfold "$@"
EOF
chmod 0755 "$PACKAGE_ROOT/usr/bin/dayfold"
chmod 0755 "$PACKAGE_ROOT/opt/dayfold/dayfold"

cat > "$PACKAGE_ROOT/usr/share/applications/dayfold.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Dayfold
Comment=Your days. Your thoughts. Your story.
Exec=dayfold
Terminal=false
Categories=Office;Utility;
StartupNotify=true
EOF

mkdir -p "$OUTPUT_DIR"
# mktemp creates the package root as 0700; installed package root must be traversable.
chmod 0755 "$PACKAGE_ROOT"
dpkg-deb --build --root-owner-group "$PACKAGE_ROOT" "$OUTPUT_DIR/dayfold_${VERSION}_${DEB_ARCH}.deb"
dpkg-deb --info "$OUTPUT_DIR/dayfold_${VERSION}_${DEB_ARCH}.deb"

tar -czf "$OUTPUT_DIR/dayfold-linux-${BUNDLE_ARCH}-${VERSION}-portable.tar.gz" \
  -C "$(dirname "$BUNDLE_DIR")" "$(basename "$BUNDLE_DIR")"

echo "Created Dayfold Linux DEB and portable archive in $OUTPUT_DIR"
