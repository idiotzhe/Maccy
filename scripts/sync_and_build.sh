#!/usr/bin/env bash
set -euo pipefail

# Sync upstream p0deje/Maccy updates onto the `custom` branch (via rebase),
# run unit tests, build Release, deep ad-hoc sign, and replace /Applications/Maccy.app.
#
# Usage:
#   ./scripts/sync_and_build.sh              # Sync upstream + test + build + install
#   ./scripts/sync_and_build.sh --build-only # Skip git sync, only test + build + install
#   ./scripts/sync_and_build.sh --push       # Also push master and custom to origin after success
#   ./scripts/sync_and_build.sh --skip-tests # Skip unit tests

BUILD_ONLY=false
DO_PUSH=false
SKIP_TESTS=false

for arg in "$@"; do
  case "$arg" in
    --build-only) BUILD_ONLY=true ;;
    --push) DO_PUSH=true ;;
    --skip-tests) SKIP_TESTS=true ;;
    -h|--help)
      sed -n '4,11p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

if [[ "$BUILD_ONLY" == false ]]; then
  if [[ -n "$(git status --porcelain)" ]]; then
    echo "Error: working tree has uncommitted changes. Please commit or stash them first." >&2
    git status --short
    exit 1
  fi

  CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
  if [[ "$CURRENT_BRANCH" != "custom" ]]; then
    echo "Switching from '$CURRENT_BRANCH' to 'custom'..."
    git checkout custom
  fi

  echo "==> Fetching upstream (p0deje/Maccy)..."
  git fetch upstream --tags

  echo "==> Updating local master branch to upstream/master..."
  git branch -f master upstream/master

  echo "==> Rebasing custom onto upstream/master..."
  if ! git rebase upstream/master; then
    echo "" >&2
    echo "Rebase paused due to merge conflicts." >&2
    echo "Resolve conflicts, then run:" >&2
    echo "  git add <resolved-files>" >&2
    echo "  git rebase --continue" >&2
    echo "  ./scripts/sync_and_build.sh --build-only" >&2
    exit 1
  fi
fi

if [[ "$SKIP_TESTS" == false ]]; then
  echo "==> Running unit tests (SharedStateTests)..."
  xcodebuild test -project Maccy.xcodeproj -scheme Maccy \
    -only-testing:MaccyTests/SharedStateTests \
    CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM=""
fi

echo "==> Building Release configuration..."
BUILD_DIR="/tmp/MaccyBuild"
rm -rf "$BUILD_DIR"
xcodebuild build -project Maccy.xcodeproj -scheme Maccy -configuration Release \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM="" \
  -derivedDataPath "$BUILD_DIR"

echo "==> Replacing /Applications/Maccy.app..."
osascript -e 'tell application "Maccy" to quit' 2>/dev/null || true
pkill -x Maccy 2>/dev/null || true
sleep 1
rm -rf /Applications/Maccy.app
ditto "$BUILD_DIR/Build/Products/Release/Maccy.app" /Applications/Maccy.app
rm -rf "$BUILD_DIR"

echo "==> Deep ad-hoc signing /Applications/Maccy.app..."
codesign --force --deep --sign - /Applications/Maccy.app

echo "==> Launching /Applications/Maccy.app..."
open /Applications/Maccy.app

if [[ "$DO_PUSH" == true ]]; then
  echo "==> Pushing master and custom to origin..."
  git push origin master
  git push --force-with-lease origin custom
fi

echo ""
echo "Done! Maccy has been updated and launched."
echo "Note: Because ad-hoc signing changes the app hash, if auto-paste stops working,"
echo "run 'tccutil reset Accessibility org.p0deje.Maccy' and re-add /Applications/Maccy.app"
echo "in System Settings -> Privacy & Security -> Accessibility."
