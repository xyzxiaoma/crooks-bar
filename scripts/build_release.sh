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

cat > "$RELEASE_DIR/CrooksBar-Windows/游玩说明.txt" <<EOF
《奸商酒馆 · Crook's Bar》Windows 版 (v${VERSION})
支持 Windows 10 / 11 (64位 x86_64)

【首次打开提示】
1. 请务必先将压缩包完整解压后再双击运行 CrooksBar.exe（请勿在压缩软件内直接双击）。
2. 如 Windows Defender SmartScreen 提示“Windows 已保护你的电脑”，点击「更多信息」→「仍要运行」即可。
3. 请保持 CrooksBar.exe 与 CrooksBar.pck 在同一文件夹内。

【操作小贴士】
- 移动鼠标环顾酒馆圆桌，左键直接点击 3D 黑匣子、桌上老千牌与左轮手枪
- [M] 开关麦克风，[V] 按键发言（可在设置中切换自由麦/按键麦）
- [F1] 查看规则图鉴，[TAB] 战况，[ESC] 暂停 / 设置
- 游戏内置自动更新检测，发现新版时可在主界面左下角一键更新
EOF

echo "[release] Packaging CrooksBar-Windows.zip..."
zip_dir "$RELEASE_DIR" "CrooksBar-Windows" "$RELEASE_DIR/CrooksBar-Windows.zip"

echo "[release] Exporting macOS (Universal arm64 + x86_64)..."
"$GODOT_BIN" --headless --path "$GODOT_DIR" --export-release "macOS" "$RELEASE_DIR/CrooksBar-macOS-raw.zip"

echo "[release] Repacking CrooksBar-macOS.zip with first-launch guide..."
mkdir -p "$RELEASE_DIR/CrooksBar-macOS-staging/CrooksBar-macOS"
unzip -q "$RELEASE_DIR/CrooksBar-macOS-raw.zip" -d "$RELEASE_DIR/CrooksBar-macOS-staging/CrooksBar-macOS"
rm -f "$RELEASE_DIR/CrooksBar-macOS-raw.zip"

cat > "$RELEASE_DIR/CrooksBar-macOS-staging/CrooksBar-macOS/首次打开说明.txt" <<EOF
《奸商酒馆 · Crook's Bar》macOS 通用版 (v${VERSION})
支持 Apple Silicon (M1/M2/M3/M4) 与 Intel Mac（Universal）

【首次打开提示（重要）】
由于本免费版本尚未经过 Apple 开发者公证，macOS 首次双击打开时可能会提示：
  “Apple 无法验证「奸商酒馆 · Crook's Bar」是否包含恶意软件” 或 “无法打开，因为无法验证开发者”。

任选以下两种方式之一即可正常游玩（只需操作一次）：

方式一（图形界面，推荐）：
  1. 双击一次「奸商酒馆 · Crook's Bar.app」，弹出拦截提示后点击「完成 / 好」。
  2. 打开「系统设置」→「隐私与安全性」，向下滚动找到「安全性」区域。
  3. 点击「仍要打开」，输入开机密码确认即可启动。

方式二（终端一行命令）：
  打开「终端 (Terminal)」，输入以下内容后回车（可将 App 图标直接拖入终端代替路径）：
    xattr -cr "奸商酒馆 · Crook's Bar.app"
  之后直接双击 App 即可打开。

【操作小贴士】
- 首次进入联机语音时请允许系统麦克风权限
- [M] 开关麦克风，[V] 按键发言，[F1] 查看规则图鉴，[ESC] 暂停 / 设置
- 游戏内置自动更新检测，发现新版时可在主界面左下角一键更新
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
