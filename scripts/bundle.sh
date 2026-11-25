#!/usr/bin/env bash
# Fast dev build: assembles build/LaunchdLens.app and signs it ad-hoc.
# Signing with a Developer ID, notarization and DMG are a separate, later step.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/assemble.sh

VERSION="${LAUNCHDLENS_VERSION:-0.1.0}"
assemble_app "$VERSION"

codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"
echo "Built $APP"
