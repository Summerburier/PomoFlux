#!/bin/bash
# Called by the Runner embed phase before Xcode signs the app.
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"
cd "$PROJECT_DIR/../rust"
export CARGO_TARGET_DIR="$PWD/target"
slices=()
for arch in ${ARCHS:?}; do
  case "$arch" in
    arm64) target=aarch64-apple-darwin ;;
    x86_64) target=x86_64-apple-darwin ;;
    *) echo "Unsupported macOS architecture $arch" >&2; exit 1 ;;
  esac
  cargo build --locked --release --target "$target"
  slices+=("$CARGO_TARGET_DIR/$target/release/libpomoflux_core.dylib")
done
dest="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
mkdir -p "$dest"
lib="$dest/libpomoflux_core.dylib"
lipo -create "${slices[@]}" -output "$lib"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --timestamp=none "$lib"
