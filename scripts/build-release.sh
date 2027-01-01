#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${VERSION_OVERRIDE:-$(awk '$1 == "MARKETING_VERSION:" { gsub(/"/, "", $2); print $2; exit }' project.yml)}"
BUILD_NUM="${BUILD_NUMBER:-$(awk '$1 == "CURRENT_PROJECT_VERSION:" { gsub(/"/, "", $2); print $2; exit }' project.yml)}"
TAG="v${VERSION}"
DIST_DIR="${ROOT_DIR}/dist"
DERIVED_DIR="${ROOT_DIR}/build/release-ci"
STAGING_DIR="${ROOT_DIR}/build/dmg-staging"
DMG_NAME="MicDock-${TAG}-macOS.dmg"
DMG_PATH="${DIST_DIR}/${DMG_NAME}"

echo "Building MicDock ${TAG} (build ${BUILD_NUM})..."

rm -rf "$DIST_DIR" "$DERIVED_DIR" "$STAGING_DIR"
mkdir -p "$DIST_DIR" "$STAGING_DIR"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Installing xcodegen from prebuilt release..."
  XG_TMP="$(mktemp -d)"
  if curl -fsSL -o "${XG_TMP}/xcodegen.zip" "https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip" \
    && unzip -q "${XG_TMP}/xcodegen.zip" -d "${XG_TMP}"; then
    export PATH="${XG_TMP}/xcodegen/bin:${PATH}"
    echo "Using prebuilt xcodegen: $(xcodegen --version)"
  else
    echo "Prebuilt download failed, falling back to Homebrew..."
    brew install xcodegen
  fi
fi

xcodegen generate

xcodebuild \
  -project MicDock.xcodeproj \
  -scheme MicDock \
  -configuration Release \
  -derivedDataPath "$DERIVED_DIR" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUM" \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_ALLOWED=YES \
  ENABLE_HARDENED_RUNTIME=NO \
  clean build

APP_PATH="${DERIVED_DIR}/Build/Products/Release/MicDock.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: Built app not found at ${APP_PATH}" >&2
  exit 1
fi

codesign --verify --deep --strict "$APP_PATH"

# Verify universal binary slices
lipo -info "${APP_PATH}/Contents/MacOS/MicDock"

cp -R "$APP_PATH" "${STAGING_DIR}/MicDock.app"
ln -s /Applications "${STAGING_DIR}/Applications"

hdiutil create \
  -volname "MicDock ${TAG}" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

(
  cd "$DIST_DIR"
  shasum -a 256 "$DMG_NAME" > SHA256SUMS.txt
)

rm -rf "$STAGING_DIR"
echo "Release package ready:"
ls -lh "$DIST_DIR"
cat "${DIST_DIR}/SHA256SUMS.txt"
