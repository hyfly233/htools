#!/bin/bash
# =============================================================================
# htools 打包脚本：生成图标 → 构建 Release .app → 重签名 → 生成可分发 .dmg
#
# 用法：
#   ./scripts/package.sh                     # 图标 + 构建 + 签名 + dmg
#   ./scripts/package.sh --no-dmg            # 只到 .app（不生成 dmg）
#   ./scripts/package.sh --icon-only         # 只重新生成图标
#   ./scripts/package.sh --no-sign           # 跳过重签名（内部测试用）
#   ./scripts/package.sh --identity "Developer ID Application: X (TEAMID)"
#   ./scripts/package.sh --notarize <keychain-profile>   # 签名 + 公证 + staple
#   ./scripts/package.sh --universal         # arm64 + x86_64（默认只编当前架构）
#   ./scripts/package.sh --dry-run           # 只打印将要执行的步骤
#   ./scripts/package.sh --allow-dev-sign    # 缺少 Developer ID 时允许退回 Apple Development
#   ./scripts/package.sh --keep-stage        # 保留 dmg 暂存目录用于排查
#
# 产物：
#   build/Build/Products/Release/htools.app
#   dist/htools-<版本>.dmg
#
# 为什么需要本脚本而不是直接 xcodebuild：
#   Xcode 用 Apple Development 身份构建时，会给包写入 com.apple.security.get-task-allow
#   （允许调试器附加）。带这个 entitlement 的包不能分发给他人。脚本用 Developer ID
#   身份 + 显式 entitlements 重新签名，把它覆盖掉。
# =============================================================================
set -euo pipefail

SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "$SCRIPT_PATH")"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_ROOT"

CONFIGURATION="Release"
SCHEME="htools"
DERIVED_DATA="$PROJECT_ROOT/build"
APP_PATH="$DERIVED_DATA/Build/Products/$CONFIGURATION/htools.app"
DIST_DIR="$PROJECT_ROOT/dist"
ENTITLEMENTS="$SCRIPT_DIR/htools-release.entitlements"

APP_NAME="htools"
VOLUME_NAME="htools"

# ── 参数解析 ──────────────────────────────────────────────────────
ICON_ONLY=false
NO_DMG=false
DO_SIGN=true
DO_NOTARIZE=false
NOTARY_PROFILE=""
SIGN_IDENTITY=""
UNIVERSAL=false
DRY_RUN=false
KEEP_STAGE=false
ALLOW_DEV_SIGN=false
ICON_SKIPPED=false
RW_DMG=""
STAGE_DIR=""
MOUNT_POINT=""
WORK_DIR=""
TEMP_DMG=""
FINAL_DMG=""
NOTARY_ZIP_DIR=""

usage() {
    awk 'NR >= 3 { if ($0 ~ /^#/) { sub(/^# ?/, ""); print } else { exit } }' "$SCRIPT_PATH"
    exit 0
}

# 参数解析会 shift 掉所有参数；先保存原始参数供 lockf 重入时恢复
ORIGINAL_ARGS=("$@")

while [ $# -gt 0 ]; do
    case "$1" in
        --icon-only)  ICON_ONLY=true ;;
        --no-dmg)     NO_DMG=true ;;
        --no-sign)    DO_SIGN=false ;;
        --notarize)
            DO_NOTARIZE=true
            shift
            NOTARY_PROFILE="${1:-}"
            if [ -z "$NOTARY_PROFILE" ] || [[ "$NOTARY_PROFILE" == -* ]]; then
                echo "✗ --notarize 需要一个 keychain profile 名（不能以 - 开头）" >&2
                echo "  先创建：xcrun notarytool store-credentials <profile> --apple-id <id> --team-id <team> --password <app-specific-pw>" >&2
                exit 1
            fi
            ;;
        --identity)
            shift
            SIGN_IDENTITY="${1:-}"
            if [ -z "$SIGN_IDENTITY" ] || [[ "$SIGN_IDENTITY" == -* ]]; then
                echo "✗ --identity 需要一个签名身份（不能以 - 开头）" >&2
                exit 1
            fi
            ;;
        --universal)  UNIVERSAL=true ;;
        --dry-run)    DRY_RUN=true ;;
        --keep-stage) KEEP_STAGE=true ;;
        --allow-dev-sign) ALLOW_DEV_SIGN=true ;;
        -h|--help)    usage ;;
        *) echo "未知参数: $1（--help 查看用法）" >&2; exit 1 ;;
    esac
    shift
done

if [ "$NO_DMG" = true ] && [ "$DO_NOTARIZE" = true ]; then
    echo "✗ --no-dmg 与 --notarize 不能同时使用" >&2
    exit 1
fi
if [ "$DO_SIGN" = false ] && [ "$DO_NOTARIZE" = true ]; then
    echo "✗ --no-sign 与 --notarize 不能同时使用" >&2
    exit 1
fi

if [ "$ICON_ONLY" = false ] && [ "$DO_SIGN" = true ] && [ ! -f "$ENTITLEMENTS" ]; then
    echo "✗ 缺少 entitlements 文件: $ENTITLEMENTS" >&2
    exit 1
fi

is_mount_point_active() {
    local mount_point="$1" mounts
    if ! mounts="$(mount 2>/dev/null)"; then
        return 1
    fi
    [[ "$mounts" == *" on $mount_point "* ]]
}

cleanup_dmg() {
    local detach_failed=false
    if [ -n "${NOTARY_ZIP_DIR:-}" ]; then
        rm -rf "$NOTARY_ZIP_DIR"
        NOTARY_ZIP_DIR=""
    fi
    if [ -n "${MOUNT_POINT:-}" ] && [ -d "$MOUNT_POINT" ]; then
        if is_mount_point_active "$MOUNT_POINT"; then
            diskutil eject "$MOUNT_POINT" >/dev/null 2>&1 || hdiutil detach "$MOUNT_POINT" >/dev/null 2>&1 || true
            if is_mount_point_active "$MOUNT_POINT"; then
                detach_failed=true
                echo "⚠ 无法卸载临时挂载点，保留现场资源: $MOUNT_POINT" >&2
            fi
        fi
        if [ "$detach_failed" = false ]; then
            rmdir "$MOUNT_POINT" 2>/dev/null || true
        fi
    fi
    if [ "$detach_failed" = true ]; then
        return
    fi
    if [ -n "${RW_DMG:-}" ]; then
        rm -f "$RW_DMG"
    fi
    if [ -n "${TEMP_DMG:-}" ]; then
        rm -f "$TEMP_DMG"
    fi
    if [ "$KEEP_STAGE" != true ] && [ -n "${WORK_DIR:-}" ]; then
        rm -rf "$WORK_DIR"
    fi
}

cleanup_all() {
    cleanup_dmg || true
}

if [ "$DRY_RUN" = false ] && [ "${HTOOLS_PACKAGE_LOCK_HELD:-0}" != "1" ]; then
    mkdir -p "$DERIVED_DATA"
    export HTOOLS_PACKAGE_LOCK_HELD=1
    if [ "${#ORIGINAL_ARGS[@]}" -gt 0 ]; then
        exec /usr/bin/lockf -t 0 "$DERIVED_DATA/.package-build.lock" /bin/bash "$SCRIPT_PATH" "${ORIGINAL_ARGS[@]}"
    else
        exec /usr/bin/lockf -t 0 "$DERIVED_DATA/.package-build.lock" /bin/bash "$SCRIPT_PATH"
    fi
fi

trap cleanup_all EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run() {
    if [ "$DRY_RUN" = true ]; then
        echo "  [dry-run] $*"
        return 0
    fi
    "$@"
}

# 校验 entitlements 文件：只允许显式 allow-list 的布尔权限，未知/危险 key 一律拒绝
# mode=outer 额外要求 app-sandbox=true 与 files.user-selected.read-only=true
validate_entitlements_file() {
    local file="$1" mode="$2" listing body line key value
    local saw_sandbox=false saw_files=false
    if [ ! -s "$file" ]; then
        [ "$mode" = "nested" ] && return 0
        return 1
    fi
    if ! /usr/libexec/PlistBuddy -c "Print" "$file" >/dev/null 2>&1; then
        return 1
    fi
    if ! listing="$(/usr/bin/plutil -p "$file" 2>/dev/null)"; then
        return 1
    fi
    if ! body="$(printf '%s\n' "$listing" | /usr/bin/sed '1d;$d')"; then
        return 1
    fi
    if [ -n "$body" ]; then
        while IFS= read -r line; do
            case "$line" in
                '  "'*'" => true'|'  "'*'" => false')
                    key="${line#  \"}"
                    key="${key%%\" => *}"
                    value="${line##* => }"
                    ;;
                *)
                    return 1
                    ;;
            esac
            case "$key" in
                com.apple.security.app-sandbox)
                    [ "$value" = "true" ] || return 1
                    saw_sandbox=true
                    ;;
                com.apple.security.files.user-selected.read-only)
                    [ "$value" = "true" ] || return 1
                    saw_files=true
                    ;;
                *)
                    return 1
                    ;;
            esac
        done <<< "$body"
    fi
    if [ "$mode" = "outer" ]; then
        [ "$saw_sandbox" = true ] && [ "$saw_files" = true ] || return 1
    fi
    return 0
}

# 从已签名项提取 entitlements 并按 allow-list 校验；失败返回非零
verify_item_entitlements() {
    local item="$1" mode="$2" tmp
    tmp="$(mktemp "${TMPDIR:-/tmp}/htools-verify-ents.XXXXXX")"
    if ! codesign -d --entitlements :- "$item" > "$tmp" 2>/dev/null; then
        rm -f "$tmp"
        return 1
    fi
    if ! validate_entitlements_file "$tmp" "$mode"; then
        rm -f "$tmp"
        return 1
    fi
    rm -f "$tmp"
    return 0
}

# ── 版本号 ────────────────────────────────────────────────────────
VERSION="0.0.0"
read_version() {
    local plist="$APP_PATH/Contents/Info.plist"
    if [ ! -f "$plist" ]; then
        if [ "$DRY_RUN" = true ]; then
            VERSION="${VERSION:-0.0.0}"
            return 0
        fi
        echo "✗ 构建产物缺少 Info.plist: $plist" >&2
        exit 1
    fi
    local short_version build_version
    short_version="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$plist" 2>/dev/null || true)"
    if [[ "$short_version" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
        VERSION="$short_version"
        return 0
    fi
    build_version="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$plist" 2>/dev/null || true)"
    if [[ "$build_version" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
        echo "⚠ CFBundleShortVersionString 无效，改用 CFBundleVersion: $build_version" >&2
        VERSION="$build_version"
        return 0
    fi
    if [ "$DRY_RUN" = true ]; then
        VERSION="${VERSION:-0.0.0}"
        return 0
    fi
    echo "✗ 无法读取有效版本号: $plist" >&2
    exit 1
}

# ── 图标生成 ──────────────────────────────────────────────────────
# Pillow 是可选依赖：图标 PNG 已在仓库里时，打包不应因为缺 Pillow 而失败。
APPICONSET="$PROJECT_ROOT/htools/Assets.xcassets/AppIcon.appiconset"

generate_icon() {
    echo "▶ 生成 App 图标..."
    if [ "$DRY_RUN" = true ]; then
        echo "  [dry-run] 跳过图标生成（不修改工作区）"
        return 0
    fi
    if ! python3 -c "import PIL" >/dev/null 2>&1; then
        if [ -n "$(find "$APPICONSET" -name '*.png' -print -quit 2>/dev/null)" ]; then
            echo "⚠ 未安装 Pillow，跳过图标生成，沿用现有 PNG。" >&2
            echo "  需要重新生成图标时：python3 -m pip install pillow" >&2
            ICON_SKIPPED=true
            return 2
        fi
        echo "✗ 未安装 Pillow 且 $APPICONSET 里没有任何 PNG。" >&2
        echo "  安装：python3 -m pip install pillow" >&2
        exit 1
    fi
    if ! python3 "$SCRIPT_DIR/generate_icon.py"; then
        echo "✗ 图标生成失败" >&2
        exit 1
    fi
    echo "✓ 图标已写入 $APPICONSET"
}

# ── 构建 ──────────────────────────────────────────────────────────
build() {
    echo "▶ 构建 $CONFIGURATION ..."
    local build_log="$DERIVED_DATA/package-build-$$.log"
    if [ "$DRY_RUN" = false ]; then
        mkdir -p "$DERIVED_DATA"
    fi

    local args=(
        -project htools.xcodeproj
        -scheme "$SCHEME"
        -configuration "$CONFIGURATION"
        -derivedDataPath "$DERIVED_DATA"
    )
    if [ "$UNIVERSAL" = true ]; then
        args+=(ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO)
    fi

    # 不要把 xcodebuild 输出管道给 tail：pipefail 会吞掉真实报错，日志写文件反而更好查
    if [ "$DRY_RUN" = true ]; then
        run xcodebuild "${args[@]}" build
    else
        if ! xcodebuild "${args[@]}" build >"$build_log" 2>&1; then
            echo "✗ 构建失败，最后 20 行日志：" >&2
            tail -20 "$build_log" >&2
            exit 1
        fi
        grep -E "^\*\* BUILD" "$build_log" || true
    fi

    if [ "$DRY_RUN" = false ] && [ ! -d "$APP_PATH" ]; then
        echo "✗ 构建产物不存在: $APP_PATH" >&2
        exit 1
    fi
    read_version
    echo "✓ .app 产物: $APP_PATH"
    echo "  版本: $VERSION"
    if [ "$DRY_RUN" = false ]; then
        echo "  架构: $(lipo -archs "$APP_PATH/Contents/MacOS/$APP_NAME" 2>/dev/null || echo 未知)"
    fi
}

# ── 选择签名身份 ──────────────────────────────────────────────────
# 优先 Developer ID（可分发给他人）；没有就退回 Apple Development（仅本机可用）。
resolve_identity() {
    if [ -n "$SIGN_IDENTITY" ]; then
        return 0
    fi
    local found matches count
    matches="$(security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/.*"\(Developer ID Application: [^"]*\)"/\1/p' || true)"
    count="$(printf '%s\n' "$matches" | sed '/^$/d' | wc -l | tr -d ' ')"
    if [ "${count:-0}" -gt 1 ]; then
        echo "✗ 发现多个 Developer ID Application 证书，请用 --identity 指定：" >&2
        printf '%s\n' "$matches" | sed 's/^/  - /' >&2
        exit 1
    fi
    found="$(printf '%s\n' "$matches" | sed '/^$/d' | head -1)"
    if [ -n "$found" ]; then
        SIGN_IDENTITY="$found"
        echo "  自动选择签名身份: $SIGN_IDENTITY"
        return 0
    fi
    found="$(security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/.*"\(Apple Development: [^"]*\)"/\1/p' | head -1 || true)"
    if [ -n "$found" ]; then
        if [ "$ALLOW_DEV_SIGN" != true ]; then
            echo "✗ 未找到 Developer ID Application 证书。" >&2
            echo "  本地测试可用 --no-sign 或显式 --allow-dev-sign（产物不可分发）。" >&2
            exit 1
        fi
        SIGN_IDENTITY="$found"
        echo "⚠ 未找到 Developer ID Application 证书，按 --allow-dev-sign 退回 Apple Development。" >&2
        echo "  该签名的包只能在本机/本团队运行，无法分发给他人。" >&2
        return 0
    fi
    echo "✗ 钥匙串里没有可用的代码签名身份。" >&2
    echo "  用 --no-sign 跳过签名，或先安装 Developer ID Application 证书。" >&2
    exit 1
}

# ── 重签名 ────────────────────────────────────────────────────────
# 顺序：先内层（框架/插件/helper），再外层 .app；--deep 已废弃，不要用。
sign_bundle() {
    if [ "$DO_SIGN" = false ]; then
        echo "▶ 跳过签名（--no-sign）：此产物不可分发"
        return 0
    fi

    if [ "$DRY_RUN" = true ]; then
        SIGN_IDENTITY="${SIGN_IDENTITY:-<dry-run-identity>}"
    else
        resolve_identity
    fi
    if [ "$DRY_RUN" = false ] && [ "$DO_NOTARIZE" = true ] && [[ "$SIGN_IDENTITY" != "Developer ID Application:"* ]]; then
        echo "✗ 公证需要 Developer ID Application 身份，当前为: $SIGN_IDENTITY" >&2
        exit 1
    fi
    if [ "$DO_SIGN" = true ]; then
        if ! validate_entitlements_file "$ENTITLEMENTS" outer; then
            echo "✗ entitlements 文件包含 allow-list 之外的权限或缺少必需项: $ENTITLEMENTS" >&2
            exit 1
        fi
    fi
    echo "▶ 重签名..."
    echo "  身份: $SIGN_IDENTITY"
    echo "  权限: ${ENTITLEMENTS}（不含 get-task-allow）"

    # 内层可执行产物先签（本工程当前没有嵌套框架，保留以应对后续引入）
    local nested
    if [ "$DRY_RUN" = true ]; then
        nested=""
    else
        if ! nested="$(find "$APP_PATH/Contents" -depth \( \
            -name "*.framework" -o -name "*.dylib" -o -name "*.app" -o -name "*.appex" \
            -o -name "*.xpc" -o -name "*.bundle" -o \( -type f -perm -u+x \) \
            \) )"; then
            echo "✗ 查找嵌套可签名产物失败: $APP_PATH/Contents" >&2
            exit 1
        fi
    fi
    if [ -n "$nested" ]; then
        while IFS= read -r item; do
            [ -n "$item" ] || continue
            if [ "$item" = "$APP_PATH/Contents/MacOS/$APP_NAME" ]; then
                continue
            fi
            if [ -f "$item" ]; then
                local file_desc
                if ! file_desc="$(file -b "$item")"; then
                    echo "✗ 无法识别嵌套产物类型: $item" >&2
                    exit 1
                fi
                if [[ "$file_desc" != *"Mach-O"* ]]; then
                    continue
                fi
            fi
            if [ -d "$item" ] && [[ "$item" == *.bundle ]]; then
                local bundle_info bundle_exe
                bundle_info="$item/Contents/Info.plist"
                if [ ! -f "$bundle_info" ]; then
                    continue
                fi
                bundle_exe="$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$bundle_info" 2>/dev/null || true)"
                if [ -z "$bundle_exe" ] || [ ! -f "$item/Contents/MacOS/$bundle_exe" ]; then
                    continue
                fi
            fi
            local nested_ents_file
            nested_ents_file="$(mktemp "${TMPDIR:-/tmp}/htools-nested-ents.XXXXXX")"
            if codesign -d --entitlements :- "$item" > "$nested_ents_file" 2>/dev/null && [ -s "$nested_ents_file" ]; then
                if ! /usr/libexec/PlistBuddy -c "Print" "$nested_ents_file" >/dev/null 2>&1; then
                    rm -f "$nested_ents_file"
                    echo "✗ 无法解析嵌套产物 entitlements: $item" >&2
                    exit 1
                fi
                /usr/libexec/PlistBuddy -c "Delete :com.apple.security.get-task-allow" "$nested_ents_file" >/dev/null 2>&1 || true
                if ! validate_entitlements_file "$nested_ents_file" nested; then
                    rm -f "$nested_ents_file"
                    echo "✗ 嵌套产物 entitlements 含 allow-list 之外的权限: $item" >&2
                    exit 1
                fi
                codesign --force --timestamp --options runtime \
                    --preserve-metadata=flags,runtime \
                    --entitlements "$nested_ents_file" \
                    --sign "$SIGN_IDENTITY" "$item"
            else
                codesign --force --timestamp --options runtime \
                    --preserve-metadata=flags,runtime \
                    --sign "$SIGN_IDENTITY" "$item"
            fi
            rm -f "$nested_ents_file"
            # 校验每个嵌套项同样满足 allow-list 且不含 get-task-allow=true
            if ! verify_item_entitlements "$item" nested; then
                echo "✗ 嵌套产物 entitlements 校验失败（格式非法或含 allow-list 外权限）: $item" >&2
                exit 1
            fi
        done <<< "$nested"
    fi

    run codesign --force --timestamp --options runtime \
        --preserve-metadata=flags,runtime \
        --entitlements "$ENTITLEMENTS" \
        --sign "$SIGN_IDENTITY" "$APP_PATH"

    if [ "$DRY_RUN" = true ]; then
        return 0
    fi

    # ── 签名校验 ──
    echo "▶ 校验签名..."
    codesign --verify --deep --strict --verbose=2 "$APP_PATH" 2>&1 | sed 's/^/  /'

    if ! verify_item_entitlements "$APP_PATH" outer; then
        echo "✗ 签名 entitlements 不符合显式 allow-list（仅 app-sandbox + files.user-selected.read-only）或含 get-task-allow" >&2
        exit 1
    fi
    local signature_info
    if ! signature_info="$(codesign -dv --verbose=4 "$APP_PATH" 2>&1)"; then
        echo "✗ 无法读取签名信息: $APP_PATH" >&2
        exit 1
    fi
    if [[ "$signature_info" != *"(runtime)"* ]]; then
        echo "✗ 签名未启用 hardened runtime" >&2
        exit 1
    fi
    echo "✓ entitlement 正确：仅允许的沙盒权限，hardened runtime 开启"
}

# ── 生成 DMG ──────────────────────────────────────────────────────
# 两阶段：先建可读写 dmg 并挂载，放入 .app 与 /Applications 软链，卸载后压缩。
# 单阶段 `-srcfolder` 只放 .app，用户拖不进"应用程序"目录。
make_dmg() {
    if [ "$NO_DMG" = true ]; then
        echo "（跳过 dmg 生成）"
        return
    fi

    FINAL_DMG="$DIST_DIR/$APP_NAME-$VERSION.dmg"

    echo "▶ 生成 dmg: $FINAL_DMG"

    if [ "$DRY_RUN" = true ]; then
        echo "  [dry-run] 临时目录组装 → 压缩 → 公证/Gatekeeper 成功后提交 $FINAL_DMG"
        return
    fi

    mkdir -p "$DIST_DIR" "$DERIVED_DATA"
    WORK_DIR="$(mktemp -d "$DERIVED_DATA/.package-work.XXXXXX")"
    RW_DMG="$WORK_DIR/$APP_NAME-rw.dmg"
    STAGE_DIR="$WORK_DIR/dmg-stage"
    TEMP_DMG="$DIST_DIR/.$APP_NAME-$VERSION.$$.dmg"

    # 先把内容摆好，再一次性写进 dmg：避免挂载/写入途中失败留下半成品
    mkdir -p "$STAGE_DIR"
    ditto "$APP_PATH" "$STAGE_DIR/$APP_NAME.app"
    ln -s /Applications "$STAGE_DIR/Applications"
    if [ "$DO_NOTARIZE" = true ]; then
        if ! xcrun stapler validate "$STAGE_DIR/$APP_NAME.app"; then
            echo "✗ 暂存 .app 的公证票据校验失败" >&2
            exit 1
        fi
    fi

    local size_mb
    size_mb="$(du -sm "$STAGE_DIR" | cut -f1)"
    # 留 30% + 20MB 余量给 HFS 元数据
    local image_mb=$(( size_mb + size_mb / 3 + 20 ))

    MOUNT_POINT="$(mktemp -d "$WORK_DIR/mnt.XXXXXX")"
    MOUNT_POINT="$(cd "$MOUNT_POINT" && pwd -P)"

    # macOS 26 起 hdiutil 的 create/attach/detach/convert 均标记为废弃，
    # 优先用 diskutil image；实际 create/attach 失败时回退 hdiutil。
    local used_diskutil=false
    if diskutil image create from --help >/dev/null 2>&1; then
        if diskutil image create from \
            --format UDRW --volumeName "$VOLUME_NAME" \
            "$STAGE_DIR" "$RW_DMG" >/dev/null 2>&1 && \
           diskutil image attach --mountOptions nobrowse --mountPoint "$MOUNT_POINT" "$RW_DMG" >/dev/null 2>&1; then
            used_diskutil=true
        else
            diskutil eject "$MOUNT_POINT" >/dev/null 2>&1 || hdiutil detach "$MOUNT_POINT" >/dev/null 2>&1 || true
            rm -f "$RW_DMG"
            rmdir "$MOUNT_POINT" 2>/dev/null || true
            MOUNT_POINT="$(mktemp -d "$WORK_DIR/mnt.XXXXXX")"
            MOUNT_POINT="$(cd "$MOUNT_POINT" && pwd -P)"
        fi
    fi
    if [ "$used_diskutil" = true ]; then
        if [ ! -d "$MOUNT_POINT/$APP_NAME.app" ]; then
            echo "✗ dmg 挂载后找不到 $APP_NAME.app" >&2
            exit 1
        fi
        if [ ! -L "$MOUNT_POINT/Applications" ] || [ "$(readlink "$MOUNT_POINT/Applications")" != "/Applications" ]; then
            echo "✗ dmg 内 /Applications 软链缺失或目标错误" >&2
            exit 1
        fi
        diskutil eject "$MOUNT_POINT" >/dev/null
        if ! diskutil image create from --format UDZO "$RW_DMG" "$TEMP_DMG" >/dev/null 2>&1; then
            echo "⚠ diskutil 压缩失败，回退 hdiutil" >&2
            rm -f "$TEMP_DMG"
            hdiutil convert "$RW_DMG" -format UDZO -ov -o "$TEMP_DMG" >/dev/null
        fi
    else
        hdiutil create -volname "$VOLUME_NAME" -srcfolder "$STAGE_DIR" \
            -fs HFS+ -format UDRW -size "${image_mb}m" -ov "$RW_DMG" >/dev/null
        hdiutil attach "$RW_DMG" -nobrowse -readwrite -mountpoint "$MOUNT_POINT" >/dev/null
        if [ ! -d "$MOUNT_POINT/$APP_NAME.app" ]; then
            echo "✗ dmg 挂载后找不到 $APP_NAME.app" >&2
            exit 1
        fi
        if [ ! -L "$MOUNT_POINT/Applications" ] || [ "$(readlink "$MOUNT_POINT/Applications")" != "/Applications" ]; then
            echo "✗ dmg 内 /Applications 软链缺失或目标错误" >&2
            exit 1
        fi
        hdiutil detach "$MOUNT_POINT" >/dev/null
        hdiutil convert "$RW_DMG" -format UDZO -ov -o "$TEMP_DMG" >/dev/null
    fi

    rmdir "$MOUNT_POINT" 2>/dev/null || true
    MOUNT_POINT=""
    rm -f "$RW_DMG"
    RW_DMG=""
    if [ "$KEEP_STAGE" = true ]; then
        echo "  保留 dmg 暂存目录: $STAGE_DIR"
    else
        rm -rf "$WORK_DIR"
    fi
    WORK_DIR=""

    echo "✓ dmg 临时产物已生成（待公证/提交）: $TEMP_DMG"
}

# ── 公证 + staple ─────────────────────────────────────────────────
notarize_app() {
    if [ "$DO_NOTARIZE" = false ]; then
        return 0
    fi
    if [ "$DO_SIGN" = false ]; then
        echo "✗ 公证需要先签名（去掉 --no-sign）" >&2
        exit 1
    fi
    local zip_path
    echo "▶ 公证 .app（profile: ${NOTARY_PROFILE}）..."
    if [ "$DRY_RUN" = true ]; then
        echo "  [dry-run] ditto 打包 $APP_PATH 后 notarytool submit 并 staple .app"
        return 0
    fi
    NOTARY_ZIP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/htools-notarize.XXXXXX")"
    zip_path="$NOTARY_ZIP_DIR/$APP_NAME.zip"
    if ! ditto -c -k --keepParent "$APP_PATH" "$zip_path"; then
        echo "✗ 打包公证 zip 失败" >&2
        exit 1
    fi
    if ! xcrun notarytool submit "$zip_path" \
        --keychain-profile "$NOTARY_PROFILE" \
        --wait; then
        echo "✗ .app 公证失败" >&2
        exit 1
    fi
    rm -rf "$NOTARY_ZIP_DIR"
    NOTARY_ZIP_DIR=""
    xcrun stapler staple "$APP_PATH"
}

notarize() {
    if [ "$DO_NOTARIZE" = false ]; then
        return 0
    fi
    if [ "$DO_SIGN" = false ]; then
        echo "✗ 公证需要先签名（去掉 --no-sign）" >&2
        exit 1
    fi

    local dmg_path="${TEMP_DMG:-$FINAL_DMG}"
    echo "▶ 公证 dmg（profile: ${NOTARY_PROFILE}）..."
    echo "  上传后 Apple 通常需要几十秒到几分钟，--wait 会一直等到出结果。"

    if [ "$DRY_RUN" = true ]; then
        echo "  [dry-run] xcrun notarytool submit $dmg_path --keychain-profile $NOTARY_PROFILE --wait"
        return 0
    fi

    if [ ! -f "$dmg_path" ]; then
        echo "✗ 待公证 dmg 不存在: $dmg_path" >&2
        exit 1
    fi

    if ! xcrun notarytool submit "$dmg_path" \
        --keychain-profile "$NOTARY_PROFILE" \
        --wait; then
        echo "✗ 公证失败，查看详情：" >&2
        echo "  xcrun notarytool log <submission-id> --keychain-profile $NOTARY_PROFILE" >&2
        exit 1
    fi

    echo "▶ staple 公证票据到 dmg..."
    xcrun stapler staple "$dmg_path"

    echo "▶ Gatekeeper 校验..."
    local spctl_ok=false
    for attempt in 1 2 3; do
        if spctl -a -vvv -t open --context context:primary-signature "$dmg_path" 2>&1 | sed 's/^/  /'; then
            spctl_ok=true
            break
        fi
        if [ "$attempt" -lt 3 ]; then
            sleep 2
        fi
    done
    if [ "$spctl_ok" != true ]; then
        echo "✗ Gatekeeper 校验失败，产物不可分发" >&2
        exit 1
    fi
    echo "✓ Gatekeeper 通过：可以直接分发给他人"
}

# ── 主流程 ────────────────────────────────────────────────────────
if [ "$ICON_ONLY" = true ]; then
    rc=0
    generate_icon || rc=$?
    if [ "$rc" -eq 2 ]; then
        echo "⚠ 未生成图标：未安装 Pillow，现有 PNG 保持不变" >&2
        exit 2
    elif [ "$rc" -ne 0 ]; then
        exit "$rc"
    fi
    if [ "$DRY_RUN" = true ]; then
        echo "✓ dry-run 完成（未修改任何文件）"
    else
        echo "✓ 图标已重新生成（需重新构建才会打进 .app）"
    fi
    exit 0
fi

rc=0
generate_icon || rc=$?
if [ "$rc" -eq 2 ]; then
    echo "⚠ 未生成图标，沿用现有 PNG 继续打包" >&2
elif [ "$rc" -ne 0 ]; then
    exit "$rc"
fi
build
sign_bundle
notarize_app
make_dmg
notarize
if [ "$NO_DMG" = false ] && [ "$DRY_RUN" = false ]; then
    if [ ! -f "$TEMP_DMG" ]; then
        echo "✗ 未找到待提交 dmg: $TEMP_DMG" >&2
        exit 1
    fi
    mv -f "$TEMP_DMG" "$FINAL_DMG"
    TEMP_DMG=""
    echo "✓ dmg 产物: $FINAL_DMG ($(du -sh "$FINAL_DMG" | cut -f1))"
fi

echo ""
echo "════════════════════════════════════════"
echo " 打包完成"
echo "  .app: $APP_PATH"
if [ "$NO_DMG" = false ]; then
    echo "  .dmg: $DIST_DIR/$APP_NAME-$VERSION.dmg"
fi
if [ "$DO_SIGN" = false ]; then
    echo "  签名: 已跳过（仅限本机测试，不可分发）"
elif [[ "$SIGN_IDENTITY" == Developer\ ID* ]]; then
    echo "  签名: $SIGN_IDENTITY"
    if [ "$DO_NOTARIZE" = false ]; then
        echo "  分发: 尚未公证。用 --notarize <profile> 生成可直接分发的 dmg。"
    fi
else
    echo "  签名: ${SIGN_IDENTITY}（仅本机/本团队可用）"
fi
echo "════════════════════════════════════════"
