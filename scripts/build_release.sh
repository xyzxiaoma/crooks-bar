#!/usr/bin/env bash
set -euo pipefail

# Build Windows (x86_64) & macOS (Universal) release archives + update manifest.
# Usage:
#   GODOT_BIN=godot VERSION=0.2.0 ./scripts/build_release.sh
#
# Optional env vars:
#   GODOT_BIN       Path to Godot 4 binary (default: godot)
#   VERSION         Release version (default: 0.2.0)
#   ENGINE_COMPAT   Engine major.minor for patch compatibility (default: 4.7)
#   RELEASE_DIR     Output directory (default: <repo>/release)
#   EXPORT_PATCH    Set to 1 to also export a standalone `.pck` patch file

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
VERSION="${VERSION:-0.2.0}"
ENGINE_COMPAT="${ENGINE_COMPAT:-4.7}"
RELEASE_DIR="${RELEASE_DIR:-$ROOT_DIR/release}"
GODOT_DIR="$ROOT_DIR/godot"

mkdir -p "$RELEASE_DIR"
rm -rf "$RELEASE_DIR/CrooksBar-Windows" "$RELEASE_DIR/CrooksBar-macOS-staging" \
       "$RELEASE_DIR/CrooksBar-Windows.zip" "$RELEASE_DIR/CrooksBar-macOS.zip" \
       "$RELEASE_DIR/CrooksBar-macOS-raw.zip"

mkdir -p "$RELEASE_DIR/CrooksBar-Windows" "$RELEASE_DIR/CrooksBar-macOS-staging"

zip_dir() {
  local base_dir="$1"
  local target_dir="$2"
  local out_zip="$3"
  if command -v zip >/dev/null 2>&1; then
    (cd "$base_dir" && zip -r -y -q "$out_zip" "$target_dir")
  else
    python3 - "$base_dir" "$target_dir" "$out_zip" <<'PYEOF'
import os, stat, sys, zipfile
base_dir, target_dir, out_zip = sys.argv[1], sys.argv[2], sys.argv[3]
root_path = os.path.join(base_dir, target_dir)
with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
    for cur_root, dirs, files in os.walk(root_path):
        for name in sorted(dirs):
            full = os.path.join(cur_root, name)
            rel = os.path.relpath(full, base_dir)
            if os.path.islink(full):
                zi = zipfile.ZipInfo(rel)
                zi.create_system = 3
                zi.external_attr = (stat.S_IFLNK | 0o777) << 16
                zf.writestr(zi, os.readlink(full))
        for name in sorted(files):
            full = os.path.join(cur_root, name)
            rel = os.path.relpath(full, base_dir)
            if os.path.islink(full):
                zi = zipfile.ZipInfo(rel)
                zi.create_system = 3
                zi.external_attr = (stat.S_IFLNK | 0o777) << 16
                zf.writestr(zi, os.readlink(full))
            else:
                st = os.lstat(full)
                zi = zipfile.ZipInfo.from_file(full, rel)
                zi.create_system = 3
                zi.external_attr = (st.st_mode & 0xFFFF) << 16
                zi.compress_type = zipfile.ZIP_DEFLATED
                with open(full, "rb") as f:
                    zf.writestr(zi, f.read())
PYEOF
  fi
}

echo "[release] Re-importing project resources (if needed)..."
"$GODOT_BIN" --headless --path "$GODOT_DIR" --import --quit || true

echo "[release] Exporting Windows Desktop (x86_64)..."
"$GODOT_BIN" --headless --path "$GODOT_DIR" --export-release "Windows Desktop" "$RELEASE_DIR/CrooksBar-Windows/CrooksBar.exe"

cat > "$RELEASE_DIR/CrooksBar-Windows/README_PLAY.txt" <<EOF
Crook's Bar · 奸商酒馆 — Windows (v${VERSION})
Requires Windows 10 / 11 (64-bit x86_64)

[First-Launch Tips / 首次打开提示]
1. Extract the ENTIRE zip archive first before running CrooksBar.exe (do not run directly inside the zip viewer).
   请务必先将压缩包完整解压后再双击运行 CrooksBar.exe（请勿在压缩软件内直接双击）。
2. If Windows Defender SmartScreen appears, click "More info" -> "Run anyway".
   如弹出 Windows Defender SmartScreen 提示，点击「更多信息」→「仍要运行」即可。
3. Keep CrooksBar.exe and CrooksBar.pck in the same folder.
   请保持 CrooksBar.exe 与 CrooksBar.pck 在同一文件夹内。

[Controls & Language / 操作与语言]
- Language auto-detects from your OS and can be switched anytime (EN / 中文) on Login, Home, or Settings.
- Move mouse to look around; Left-click the 3D Black Box, cheat cards, or revolver directly.
- [M] Mute/unmute mic, [V] Push-to-Talk, [F1] House Rules, [TAB] Live Stats, [ESC] Menu / Settings.
- Built-in auto-updater: click the version badge at the bottom-left on the Home screen to hot-patch.
EOF

echo "[release] Packaging CrooksBar-Windows.zip..."
zip_dir "$RELEASE_DIR" "CrooksBar-Windows" "$RELEASE_DIR/CrooksBar-Windows.zip"

echo "[release] Exporting macOS (Universal arm64 + x86_64)..."
"$GODOT_BIN" --headless --path "$GODOT_DIR" --export-release "macOS" "$RELEASE_DIR/CrooksBar-macOS-raw.zip"

echo "[release] Repacking CrooksBar-macOS.zip with first-launch guide..."
mkdir -p "$RELEASE_DIR/CrooksBar-macOS-staging/CrooksBar-macOS"
unzip -q "$RELEASE_DIR/CrooksBar-macOS-raw.zip" -d "$RELEASE_DIR/CrooksBar-macOS-staging/CrooksBar-macOS"
rm -f "$RELEASE_DIR/CrooksBar-macOS-raw.zip"

cat > "$RELEASE_DIR/CrooksBar-macOS-staging/CrooksBar-macOS/README_FIRST_LAUNCH.txt" <<EOF
Crook's Bar · 奸商酒馆 — macOS Universal (v${VERSION})
Supports Apple Silicon (M1–M4) & Intel Mac

[First-Launch Note (Important) / 首次打开提示（重要）]
This free open-source build is not Apple-notarized yet. On first launch, macOS may show:
"Apple could not verify Crook's Bar is free of malware" / "无法验证开发者".

Choose either option below (only needed once):

Option 1 (System Settings, Recommended / 图形界面推荐):
  1. Double-click the .app once, then click "Done / OK" on the warning.
  2. Open System Settings -> Privacy & Security, scroll down to Security.
  3. Click "Open Anyway" and confirm with your password.
  （系统设置 → 隐私与安全性 → 安全性 → 点击「仍要打开」）

Option 2 (One Terminal command / 终端一行命令):
  Open Terminal and run:
    xattr -cr "奸商酒馆 · Crook's Bar.app"
  Then double-click the app to launch normally.

[Controls & Language / 操作与语言]
- Allow Microphone permission when prompted for 3D spatial voice chat.
- Language auto-detects from macOS and can be switched anytime (EN / 中文) on Login, Home, or Settings.
- [M] Toggle mic, [V] Push-to-Talk, [F1] House Rules, [ESC] Menu / Settings.
EOF

zip_dir "$RELEASE_DIR/CrooksBar-macOS-staging" "CrooksBar-macOS" "$RELEASE_DIR/CrooksBar-macOS.zip"
rm -rf "$RELEASE_DIR/CrooksBar-macOS-staging"

sha256_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

size_file() {
  stat -c%s "$1" 2>/dev/null || stat -f%z "$1"
}

WIN_SHA="$(sha256_file "$RELEASE_DIR/CrooksBar-Windows.zip")"
MAC_SHA="$(sha256_file "$RELEASE_DIR/CrooksBar-macOS.zip")"
WIN_SIZE="$(size_file "$RELEASE_DIR/CrooksBar-Windows.zip")"
MAC_SIZE="$(size_file "$RELEASE_DIR/CrooksBar-macOS.zip")"

PATCH_JSON="null"
MIN_BASE_VERSION="${MIN_BASE_VERSION:-0.2.0}"
if [ "${EXPORT_PATCH:-0}" = "1" ]; then
  PATCH_FILE="$RELEASE_DIR/patch-${VERSION}.pck"
  echo "[release] Exporting compact hot-patch pack patch-${VERSION}.pck..."
  "$GODOT_BIN" --headless --path "$GODOT_DIR" --export-pack "HotPatch" "$PATCH_FILE"
  PATCH_SHA="$(sha256_file "$PATCH_FILE")"
  PATCH_SIZE="$(size_file "$PATCH_FILE")"
  PATCH_JSON=$(cat <<PJSON
{
    "url": "https://ziyuanzhan.xyz/updates/patch-${VERSION}.pck",
    "fallback_urls": [
      "https://github.com/xyzxiaoma/crooks-bar/releases/download/v${VERSION}/patch-${VERSION}.pck"
    ],
    "sha256": "${PATCH_SHA}",
    "size_bytes": ${PATCH_SIZE},
    "min_base_version": "${MIN_BASE_VERSION}"
  }
PJSON
)
fi

TODAY="$(date -u +%Y-%m-%d)"
cat > "$RELEASE_DIR/manifest.json" <<EOF
{
  "version": "${VERSION}",
  "min_required_version": "${MIN_REQUIRED_VERSION:-0.2.0}",
  "engine_compat": "${ENGINE_COMPAT}",
  "release_date": "${TODAY}",
  "notes": "${RELEASE_NOTES:-1. 修复 macOS/Windows 应用图标偏移问题，升级为居中深色酒馆徽章图标\\n2. 优化游戏内徽章透明度与居中对齐\\n3. 验证应用内 .pck 轻量热更新与自动重启流程}",
  "patch": ${PATCH_JSON},
  "downloads": {
    "windows": {
      "url": "https://github.com/xyzxiaoma/crooks-bar/releases/download/v${VERSION}/CrooksBar-Windows.zip",
      "fallback_urls": [],
      "sha256": "${WIN_SHA}",
      "size_bytes": ${WIN_SIZE}
    },
    "macos": {
      "url": "https://github.com/xyzxiaoma/crooks-bar/releases/download/v${VERSION}/CrooksBar-macOS.zip",
      "fallback_urls": [],
      "sha256": "${MAC_SHA}",
      "size_bytes": ${MAC_SIZE}
    }
  }
}
EOF

echo "[release] Done!"
ls -lh "$RELEASE_DIR/CrooksBar-Windows.zip" "$RELEASE_DIR/CrooksBar-macOS.zip" "$RELEASE_DIR/manifest.json"
