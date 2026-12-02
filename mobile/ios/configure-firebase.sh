#!/usr/bin/env bash
set -euo pipefail
source_plist="$SRCROOT/Runner/GoogleService-Info.plist"
target_plist="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/GoogleService-Info.plist"
IFS=',' read -ra defines <<< "${DART_DEFINES:-}"
for item in "${defines[@]}"; do
  if [[ "$(printf '%s' "$item" | base64 -D)" == "DEMO=false" ]]; then
    if [[ ! -f "$source_plist" ]]; then
      echo "error: Add ios/Runner/GoogleService-Info.plist for cloud builds."
      exit 1
    fi
    mkdir -p "$(dirname "$target_plist")"
    cp "$source_plist" "$target_plist"
    exit 0
  fi
done
if [[ -f "$target_plist" ]]; then
  unlink "$target_plist"
fi
