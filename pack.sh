#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Resources/Info.plist)
EXEC_NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" Resources/Info.plist)
PUBLISHED_AT=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

echo "=================================================="
echo " Building CoolMac v${VERSION} (Build ${BUILD})"
echo "=================================================="

echo "=== 1. Building CoolMac Standard (Low Power Release) ==="
WAS_RUNNING=0
if pgrep -x "CoolMac" >/dev/null 2>&1 || pgrep -x "MacFanController" >/dev/null 2>&1; then
  WAS_RUNNING=1
  echo "=== Terminating stale running instance for clean package update ==="
  pkill -x "CoolMac" 2>/dev/null || true
  pkill -x "MacFanController" 2>/dev/null || true
  sleep 0.5
  if pgrep -x "CoolMac" >/dev/null 2>&1 || pgrep -x "MacFanController" >/dev/null 2>&1; then
    pkill -9 -x "CoolMac" 2>/dev/null || true
    pkill -9 -x "MacFanController" 2>/dev/null || true
    sleep 0.2
  fi
fi
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "=== Assembling CoolMac.app (Low Power) ==="
rm -rf CoolMac.app MacFanController.app
mkdir -p CoolMac.app/Contents/MacOS \
         CoolMac.app/Contents/Resources

cp "${BIN_DIR}/MacFanController" "CoolMac.app/Contents/MacOS/${EXEC_NAME}"
cp "${BIN_DIR}/MacFanHelper" CoolMac.app/Contents/MacOS/MacFanHelper
cp Resources/Info.plist CoolMac.app/Contents/Info.plist
printf 'APPL????' > CoolMac.app/Contents/PkgInfo
cp Resources/AppIcon.icns CoolMac.app/Contents/Resources/AppIcon.ns_tmp && mv CoolMac.app/Contents/Resources/AppIcon.ns_tmp CoolMac.app/Contents/Resources/AppIcon.icns
chmod +x CoolMac.app/Contents/MacOS/*

SIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 '"Apple Development:' | sed -E 's/.*"([^"]+)".*/\1/' || true)
fi
if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 '"FocusIn Signing' | sed -E 's/.*"([^"]+)".*/\1/' || true)
fi
if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY="-"
fi
echo "=== Signing CoolMac.app (Identity: ${SIGN_IDENTITY}) ==="
codesign --force --sign "${SIGN_IDENTITY}" CoolMac.app/Contents/MacOS/MacFanHelper
codesign --force --sign "${SIGN_IDENTITY}" "CoolMac.app/Contents/MacOS/${EXEC_NAME}"
codesign --force --sign "${SIGN_IDENTITY}" CoolMac.app
codesign --verify --deep --strict --verbose=2 CoolMac.app

echo "=== Creating CoolMac.dmg (Low Power Package) ==="
rm -rf .dmg_stage MacFanController.dmg CoolMac.dmg
mkdir -p .dmg_stage
cp -R CoolMac.app .dmg_stage/CoolMac.app
ln -s /Applications .dmg_stage/Applications
hdiutil create -volname "CoolMac" -srcfolder .dmg_stage -ov -format UDZO CoolMac.dmg
cp CoolMac.dmg MacFanController.dmg
rm -rf .dmg_stage

SHA256_LOW=$(shasum -a 256 CoolMac.dmg | awk '{print $1}')
echo "✅ CoolMac.dmg SHA-256: ${SHA256_LOW}"



if [ -d "web" ]; then
  echo "=== 3. Syncing Both DMGs & version.json to web/ ==="
  cp CoolMac.dmg web/CoolMac.dmg
  cp CoolMac.dmg web/MacFanController.dmg


  # Update SHA-256 hashes in HTML
  sed -i '' -E "s/<span class=\"cmd-hash cmd-hash-low\">[a-f0-9]*<\/span>/<span class=\"cmd-hash cmd-hash-low\">${SHA256_LOW}<\/span>/g" web/index.html

  sed -i '' -E "s/<span class=\"cmd-hash\">[a-f0-9]*<\/span>/<span class=\"cmd-hash\">${SHA256_LOW}<\/span>/g" web/index.html



  cat > web/version.json <<EOF
{
  "version": "${VERSION}",
  "build": ${BUILD},
  "publishedAt": "${PUBLISHED_AT}",
  "downloadURL": "https://coolmac.pages.dev/CoolMac.dmg",
  "sha256": "${SHA256_LOW}",
  "editions": {
    "lowPower": {
      "name": "CoolMac (Low Power)",
      "downloadURL": "https://coolmac.pages.dev/CoolMac.dmg",
      "sha256": "${SHA256_LOW}",
      "pollingInterval": "5.0s",
      "description": "Optimized for battery life and whisper-quiet operation with adaptive 5.0s background polling."
    }
  },
  "releaseNotes": "CoolMac v${VERSION} (Build ${BUILD}): Optimized Low Power Edition with adaptive 5.0s background polling for maximum battery efficiency."
}
EOF
fi

echo "=== Packaging Complete ==="
echo "Low Power DMG:  $(pwd)/CoolMac.dmg (${SHA256_LOW})"


if [ -d "web" ] && [ "${SKIP_WEB_SYNC:-0}" != "1" ]; then
  echo "=== 4. Deploying to Website (coolmac.pages.dev) ==="
  if command -v bunx >/dev/null 2>&1; then
    bunx wrangler pages deploy web --project-name=coolmac --branch=main --commit-dirty=true
  elif command -v npx >/dev/null 2>&1; then
    npx -y wrangler pages deploy web --project-name=coolmac --branch=main --commit-dirty=true
  else
    echo "⚠️ Warning: neither bunx nor npx found; skipping live web deployment."
  fi
fi

if [ "${SKIP_GITHUB_SYNC:-0}" != "1" ]; then
  echo "=== 5. Syncing Code to GitHub (coolmac & boost) ==="
  if command -v git >/dev/null 2>&1 && [ -d ".git" ]; then
    if [ -z "$(git config --get user.email || true)" ]; then
      git config user.name "marco"
      git config user.email "181680905+marco-crypto-debug@users.noreply.github.com"
    fi

    git rm -r --cached "CoolMac Boost.app" 2>/dev/null || true
    git add -A

    if ! git diff --cached --quiet; then
      COMMIT_MSG="chore(release): release v${VERSION} (Build ${BUILD})"
      git commit -m "$COMMIT_MSG"
      echo "✅ Committed: $COMMIT_MSG"
    else
      echo "ℹ️ Working tree clean; no code changes to commit."
    fi

    git push origin main 2>/dev/null && echo "✅ Pushed to GitHub origin main (coolmac)." || echo "⚠️ Warning: git push origin failed (offline or remote access denied); continuing."


  fi

  if command -v gh >/dev/null 2>&1; then
    echo "=== 6. Syncing Releases to GitHub (coolmac & boost) ==="
    # 1. coolmac repo
    gh repo edit marco-crypto-debug/coolmac --visibility public 2>/dev/null || true
    TAG="v${VERSION}"
    if gh release view "$TAG" --repo marco-crypto-debug/coolmac >/dev/null 2>&1; then
      echo "Updating release assets on coolmac for $TAG..."
      gh release upload "$TAG" CoolMac.dmg --repo marco-crypto-debug/coolmac --clobber 2>/dev/null && echo "✅ Updated coolmac release assets for $TAG." || echo "⚠️ Note: gh release upload skipped (remote error)."
    else
      echo "Creating new release $TAG on coolmac..."
      gh release create "$TAG" CoolMac.dmg \
        --repo marco-crypto-debug/coolmac \
        --title "CoolMac v${VERSION} (Build ${BUILD})" \
        --notes "CoolMac v${VERSION} (Build ${BUILD}) production release: includes Low Power Edition (CoolMac.dmg)." 2>/dev/null && echo "✅ Created coolmac release $TAG." || echo "⚠️ Note: gh release create skipped (remote error)."
    fi


  fi
fi

if [ "$WAS_RUNNING" = "1" ]; then
  echo "=== Relaunching freshly packaged CoolMac ==="
  open CoolMac.app
fi

echo "=== All Packaging and Deployment Pipelines Finished Successfully ==="
