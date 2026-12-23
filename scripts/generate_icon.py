#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
htools App 图标生成脚本
=======================
用 PIL 生成 macOS AppIcon 所需的全部 10 个尺寸 PNG，
写入 htools/Assets.xcassets/AppIcon.appiconset/ 并更新 Contents.json。
同时产出 .icns（供打包脚本使用）。

图标设计：蓝靛渐变圆角方块 + 白色粗体 "H"。
用法：
    python3 scripts/generate_icon.py [--output-dir 目录]
"""

import argparse
import ctypes
import errno
import json
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont, ImageFilter

# ── 常量 ──────────────────────────────────────────────────────────
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
APPSET_DIR = os.path.join(
    PROJECT_ROOT, "htools", "Assets.xcassets", "AppIcon.appiconset"
)
BASE_SIZE = 1024  # 主图尺寸（512@2x 的上游）

# 尺寸表：(文件名, 像素边长)
SIZES = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

# AppIcon Contents.json 槽位顺序与文件名按 (size, scale) 对应
SLOT_ORDER = [
    ("16x16", "1x"), ("16x16", "2x"),
    ("32x32", "1x"), ("32x32", "2x"),
    ("128x128", "1x"), ("128x128", "2x"),
    ("256x256", "1x"), ("256x256", "2x"),
    ("512x512", "1x"), ("512x512", "2x"),
]
assert len(SLOT_ORDER) == len(SIZES), "SLOT_ORDER 与 SIZES 数量必须一致"
SLOT_FILENAMES = {slot: filename for slot, (filename, _) in zip(SLOT_ORDER, SIZES)}

# 渐变配色：顶部 → 底部（蓝 → 靛）
GRAD_TOP = (10, 132, 255)      # #0A84FF
GRAD_BOTTOM = (48, 35, 174)    # #3023AE


# ── 绘制主图 ──────────────────────────────────────────────────────
def lerp(a: tuple, b: tuple, t: float) -> tuple:
    """两个 RGB 颜色线性插值"""
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def draw_base(size: int) -> Image.Image:
    """绘制 1024 主图：渐变圆角方块 + 白 H + 高光"""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # 背景：垂直渐变（逐行填充）
    for y in range(size):
        t = y / (size - 1)
        color = lerp(GRAD_TOP, GRAD_BOTTOM, t)
        draw.line([(0, y), (size, y)], fill=color + (255,))

    # 圆角遮罩（macOS 风格圆角 ≈ 22.5%）
    radius = int(size * 0.225)
    mask = Image.new("L", (size, size), 0)
    mask_draw = ImageDraw.Draw(mask)
    mask_draw.rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=radius, fill=255
    )
    img.putalpha(mask)

    # 顶部高光（柔和椭圆）
    highlight = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    hd = ImageDraw.Draw(highlight)
    hd.ellipse(
        [int(size * 0.12), int(size * 0.05), int(size * 0.88), int(size * 0.55)],
        fill=(255, 255, 255, 28),
    )
    highlight = highlight.filter(ImageFilter.GaussianBlur(size * 0.06))
    img = Image.alpha_composite(img, highlight)

    # 中央白色粗体 "H"
    font = load_font(size)
    text = "H"
    xy = centered_text_xy(font, text, size)
    text_img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    td = ImageDraw.Draw(text_img)
    td.text(xy, text, font=font, fill=(255, 255, 255, 255))
    img = Image.alpha_composite(img, text_img)
    # 重新应用圆角遮罩，确保高光模糊/文字不会在圆角外留下非零 alpha
    img.putalpha(mask)

    return img


def load_font(size: int) -> ImageFont.FreeTypeFont:
    """加载系统粗体字体（按可用性回退）"""
    candidates = [
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
        "/System/Library/Fonts/SFNS.ttf",
    ]
    target_size = int(size * 0.52)
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size=target_size)
            except Exception as exc:
                print(f"⚠ 字体候选加载失败 {path}: {exc}", file=sys.stderr)
                continue
    try:
        return ImageFont.load_default(size=target_size)
    except TypeError:
        print("⚠ 当前 Pillow 不支持带字号的默认字体，回退小字号默认字体。", file=sys.stderr)
        return ImageFont.load_default()


def centered_text_xy(font, text: str, size: int):
    """计算文本居中绘制的左上角坐标"""
    bbox = font.getbbox(text)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    x = (size - text_w) // 2 - bbox[0]
    y = (size - text_h) // 2 - bbox[1]
    return (x, y)


# ── 输出 ──────────────────────────────────────────────────────────
_RENAME_SWAP = 0x00000002
try:
    _libc = ctypes.CDLL(None, use_errno=True)
except OSError:
    _libc = None


def swap_directories(path_a: str, path_b: str) -> None:
    """用 macOS renamex_np(RENAME_SWAP) 原子交换两个目录"""
    renamex_np = getattr(_libc, "renamex_np", None) if _libc is not None else None
    if renamex_np is None:
        raise OSError(
            errno.ENOSYS,
            "当前平台不支持 renamex_np(RENAME_SWAP)，需要 macOS",
            path_a,
            None,
            path_b,
        )
    result = renamex_np(os.fsencode(path_a), os.fsencode(path_b), ctypes.c_uint(_RENAME_SWAP))
    if result != 0:
        err = ctypes.get_errno()
        raise OSError(err, os.strerror(err), path_a, None, path_b)


def atomic_write(path: str, data: bytes, default_mode: int = 0o644) -> None:
    """同目录临时文件 + fsync/close + os.replace 原子替换目标文件"""
    directory = os.path.dirname(os.path.abspath(path))
    os.makedirs(directory, exist_ok=True)
    mode = default_mode
    if os.path.exists(path):
        mode = os.stat(path).st_mode & 0o777
    fd, temp_path = tempfile.mkstemp(prefix=".tmp-", dir=directory)
    file_obj = None
    try:
        try:
            file_obj = os.fdopen(fd, "wb")
        except Exception:
            os.close(fd)
            raise
        with file_obj as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(temp_path, mode)
        os.replace(temp_path, path)
    except Exception:
        if os.path.exists(temp_path):
            os.remove(temp_path)
        raise


def write_pngs(base: Image.Image, output_dir: str) -> None:
    """把主图缩放到各尺寸并写入 appiconset"""
    os.makedirs(output_dir, exist_ok=True)
    for filename, px in SIZES:
        resized = base.resize((px, px), Image.LANCZOS)
        resized.save(os.path.join(output_dir, filename), format="PNG")
        print(f"  ✓ {filename} ({px}x{px})")


def update_contents_json(output_dir: str) -> None:
    """更新 Contents.json 的 filename 字段（按 size/scale 匹配并补齐槽位）"""
    contents_path = os.path.join(output_dir, "Contents.json")
    if os.path.exists(contents_path):
        try:
            with open(contents_path, "r", encoding="utf-8") as f:
                data = json.load(f)
        except (json.JSONDecodeError, OSError) as exc:
            raise ValueError(f"Contents.json 解析失败: {contents_path}: {exc}") from exc
    else:
        data = {"info": {"author": "xcode", "version": 1}}

    if not isinstance(data, dict):
        raise ValueError(f"Contents.json 顶层必须是对象: {contents_path}")
    images = data.get("images", [])
    if not isinstance(images, list):
        raise ValueError(f"Contents.json images 字段必须是数组: {contents_path}")

    existing_by_slot = {}
    other_images = []
    for image in images:
        if isinstance(image, dict) and image.get("idiom") == "mac":
            slot = (image.get("size"), image.get("scale"))
            if slot in SLOT_FILENAMES:
                if slot not in existing_by_slot:
                    existing_by_slot[slot] = image
                continue
        other_images.append(image)

    new_images = []
    for slot in SLOT_ORDER:
        image = existing_by_slot.get(slot, {})
        image["idiom"] = "mac"
        image["size"] = slot[0]
        image["scale"] = slot[1]
        image["filename"] = SLOT_FILENAMES[slot]
        new_images.append(image)
    data["images"] = new_images + other_images
    data.setdefault("info", {"author": "xcode", "version": 1})

    payload = (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    atomic_write(contents_path, payload)
    print(f"  ✓ Contents.json 已更新（{len(new_images)} 个槽位）")


def build_icns(output_dir: str, icns_path: str) -> bool:
    """用 iconutil 从临时 iconset 生成 .icns；失败返回 False"""
    if shutil.which("iconutil") is None:
        print("  ✗ 未找到 iconutil（需要 macOS 命令行工具）", file=sys.stderr)
        return False

    iconset_dir = tempfile.mkdtemp(prefix="htools-appicon-", suffix=".iconset")
    try:
        # iconutil 命名规范与 SIZES 一致
        for filename, _ in SIZES:
            src = os.path.join(output_dir, filename)
            shutil.copy2(src, os.path.join(iconset_dir, filename))

        result = subprocess.run(
            ["iconutil", "-c", "icns", iconset_dir, "-o", icns_path],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            print(f"  ✗ icns 生成失败: {result.stderr}", file=sys.stderr)
            return False
        print(f"  ✓ {os.path.basename(icns_path)} 已生成")
        return True
    finally:
        shutil.rmtree(iconset_dir, ignore_errors=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="生成 htools App 图标")
    parser.add_argument(
        "--output-dir",
        default=APPSET_DIR,
        help="图标输出目录（默认 AppIcon.appiconset）",
    )
    parser.add_argument(
        "--icns",
        default=os.path.join(PROJECT_ROOT, "build", "htools.icns"),
        help=".icns 输出路径（默认 build/htools.icns）",
    )
    parser.add_argument(
        "--no-icns",
        action="store_true",
        help="只生成 PNG 与 Contents.json，不依赖 iconutil",
    )
    args = parser.parse_args()

    if not args.no_icns and shutil.which("iconutil") is None:
        print("✗ 未找到 iconutil（需要 macOS 命令行工具）；可加 --no-icns 只生成 PNG", file=sys.stderr)
        return 1

    print("绘制主图（1024×1024）...")
    base = draw_base(BASE_SIZE)

    # 先写入临时目录，全部生成成功后用目录级替换提交，避免半更新
    staging_dir = tempfile.mkdtemp(prefix="htools-appicon-stage-")
    commit_dir = None
    try:
        existing_contents = os.path.join(args.output_dir, "Contents.json")
        if os.path.exists(existing_contents):
            shutil.copy2(existing_contents, os.path.join(staging_dir, "Contents.json"))
        print("写入 PNG ...")
        write_pngs(base, staging_dir)
        print("更新 Contents.json ...")
        try:
            update_contents_json(staging_dir)
        except ValueError as exc:
            print(f"✗ {exc}", file=sys.stderr)
            return 1

        staged_icns = None
        if not args.no_icns:
            print("生成 .icns ...")
            staged_icns = os.path.join(staging_dir, "htools.icns")
            if not build_icns(staging_dir, staged_icns):
                print("✗ 图标生成失败（未修改资源目录）", file=sys.stderr)
                return 1

        output_dir = os.path.abspath(args.output_dir)
        parent_dir = os.path.dirname(output_dir)
        os.makedirs(parent_dir, exist_ok=True)
        commit_dir = tempfile.mkdtemp(prefix=".AppIcon-commit-", dir=parent_dir)
        had_existing = os.path.isdir(output_dir)
        if had_existing:
            # 保留目录内其它文件与 Contents.json 中保留的自定义资源
            shutil.copytree(output_dir, commit_dir, dirs_exist_ok=True)
            os.chmod(commit_dir, os.stat(output_dir).st_mode & 0o777)
        else:
            os.chmod(commit_dir, 0o755)
        for filename, _ in SIZES:
            shutil.copy2(
                os.path.join(staging_dir, filename),
                os.path.join(commit_dir, filename),
            )
        shutil.copy2(
            os.path.join(staging_dir, "Contents.json"),
            os.path.join(commit_dir, "Contents.json"),
        )

        # 目录级原子交换/重命名；commit_dir 保存旧目录，失败时可回滚
        if had_existing:
            swap_directories(commit_dir, output_dir)
        else:
            os.rename(commit_dir, output_dir)
        try:
            if staged_icns is not None:
                with open(staged_icns, "rb") as src:
                    atomic_write(args.icns, src.read())
        except Exception:
            # icns 写入失败：回滚资源目录
            if had_existing:
                swap_directories(commit_dir, output_dir)
            elif os.path.isdir(output_dir):
                # commit_dir 路径在 rename 后已空闲，可直接改回用作回滚目录
                os.rename(output_dir, commit_dir)
            raise
        if had_existing and commit_dir and os.path.exists(commit_dir):
            shutil.rmtree(commit_dir, ignore_errors=True)
        commit_dir = None
    except OSError as exc:
        print(f"✗ 写入图标失败: {exc}", file=sys.stderr)
        return 1
    finally:
        shutil.rmtree(staging_dir, ignore_errors=True)
        if commit_dir and os.path.exists(commit_dir):
            shutil.rmtree(commit_dir, ignore_errors=True)

    print("完成 ✅")
    return 0


if __name__ == "__main__":
    sys.exit(main())
