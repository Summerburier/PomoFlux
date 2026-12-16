#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 <bundle_dir> <version> <output_deb>" >&2
  exit 1
fi

bundle_dir="$1"
raw_version="$2"
output_deb="$3"
ver="${raw_version#v}"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

mkdir -p \
  "$stage/DEBIAN" \
  "$stage/opt/pomoflux" \
  "$stage/usr/bin" \
  "$stage/usr/share/applications" \
  "$stage/usr/share/icons/hicolor/256x256/apps" \
  "$stage/usr/share/icons/hicolor/512x512/apps" \
  "$(dirname "$output_deb")"

cp -a "$bundle_dir/." "$stage/opt/pomoflux/"
chmod 0755 "$stage/opt/pomoflux/pomoflux"

cat <<'EOF' > "$stage/usr/bin/pomoflux"
#!/bin/sh
exec /opt/pomoflux/pomoflux "$@"
EOF
chmod 0755 "$stage/usr/bin/pomoflux"

cat <<'EOF' > "$stage/usr/share/applications/pomoflux.desktop"
[Desktop Entry]
Type=Application
Name=PomoFlux
Comment=Focus timer and task manager
Exec=/opt/pomoflux/pomoflux
Icon=pomoflux
Terminal=false
Categories=Utility;Office;
StartupWMClass=com.summerburier.pomoflux
EOF

cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png \
  "$stage/usr/share/icons/hicolor/256x256/apps/pomoflux.png"
cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png \
  "$stage/usr/share/icons/hicolor/512x512/apps/pomoflux.png"

cat <<EOF > "$stage/DEBIAN/control"
Package: pomoflux
Version: $ver
Section: utils
Priority: optional
Architecture: amd64
Maintainer: Summerburier <111143314+Summerburier@users.noreply.github.com>
Depends: libgtk-3-0t64 | libgtk-3-0, libayatana-appindicator3-1, libsecret-1-0, libnotify4
Description: PomoFlux desktop focus timer and task manager
 Flutter and Rust driven Pomodoro timer with task management,
 Todoist synchronization and focus statistics.
EOF

dpkg-deb --root-owner-group --build "$stage" "$output_deb"
dpkg-deb --info "$output_deb"
