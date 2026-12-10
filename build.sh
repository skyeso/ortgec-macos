#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="Örtgeç"
EXEC_NAME="Ortgec"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RES_DIR="${CONTENTS_DIR}/Resources"
ARCH="$(uname -m)"

rm -rf "${BUILD_DIR}"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "${RES_DIR}/AppIcon.icns"
fi
printf "APPL????" > "${CONTENTS_DIR}/PkgInfo"

swiftc \
    -O \
    -whole-module-optimization \
    -target "${ARCH}-apple-macosx13.0" \
    -framework Cocoa \
    -framework QuartzCore \
    -framework ServiceManagement \
    -Xlinker -dead_strip \
    Sources/Preferences.swift \
    Sources/NotchOverlayController.swift \
    Sources/AppDelegate.swift \
    Sources/main.swift \
    -o "${MACOS_DIR}/${EXEC_NAME}"

strip -x "${MACOS_DIR}/${EXEC_NAME}"
codesign --force --deep --sign - "${APP_BUNDLE}" >/dev/null 2>&1 || true
