from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
MARKETING_DIR = ROOT / "marketing-images"
OUTPUT_DIR = MARKETING_DIR / "carousel-post"
PREVIEW_PATH = OUTPUT_DIR / "preview_grid.png"
APP_ICON_PATH = ROOT / "AccountingApp/Resources/Assets.xcassets/AppIcon.appiconset/Icon-1024.png"

TITLE_FONT_PATH = "/System/Library/Fonts/Supplemental/Futura.ttc"
BODY_FONT_PATH = "/System/Library/Fonts/Supplemental/GillSans.ttc"

CANVAS_SIZE = (1080, 1350)
BACKGROUND = (250, 250, 250)
TEXT_PRIMARY = (24, 28, 38)
TEXT_SECONDARY = (90, 96, 110)
TEXT_MUTED = (130, 136, 148)


@dataclass(frozen=True)
class SlideSpec:
    order: int
    output_stem: str
    title: str
    description: str = ""
    source: str | None = None
    kind: str = "screenshot"


SLIDES: list[SlideSpec] = [
    SlideSpec(
        0,
        "cover",
        "Household Accounting App",
        kind="cover",
    ),
    SlideSpec(
        1,
        "home_page",
        "Home",
        "Start each month from one simple control center. Create a new month session or move straight into the current workflow.",
        "home_page.png",
    ),
    SlideSpec(
        2,
        "new_month_session_panel",
        "New Month Session",
        "Set the month and opening budget clearly so every income, allocation, and expense belongs to the right session.",
        "new_month_session_panel.png",
    ),
    SlideSpec(
        3,
        "at_a_glance",
        "Month at a Glance",
        "See the active month and the remaining balance immediately without opening a deeper view.",
        "at_a_glance.png",
    ),
    SlideSpec(
        4,
        "session_panel",
        "Current Session",
        "Keep the opening budget, allocations, income, and expenses together in one focused monthly summary.",
        "session_panel.png",
    ),
    SlideSpec(
        5,
        "new_entry_panel",
        "New Entry",
        "Add budget, income, or expense entries with category details and budget-awareness before saving.",
        "new_entry_panel.png",
    ),
    SlideSpec(
        6,
        "recent_entries",
        "Recent Entries",
        "Review the latest activity quickly and remove mistakes before they affect the rest of the month.",
        "recent_entries.png",
    ),
    SlideSpec(
        7,
        "overall_statistics_budget_remaining_expense_share_by_category",
        "Statistics",
        "Open the analytics view to understand category performance, remaining budget, and overall monthly behavior.",
        "overall_statistics_budget_remaining_expense_share_by_category.png",
    ),
    SlideSpec(
        8,
        "remaining_by_category_top_expense_categories",
        "Category Breakdown",
        "Compare what is left in each category and spot the expense areas that are driving most of the spending.",
        "remaining_by_category_top_expense_categories.png",
    ),
    SlideSpec(
        9,
        "overall_statistics_panel",
        "Overall Statistics",
        "Follow category changes across sessions to see how spending and budget allocation evolve over time.",
        "overall_statistics_panel.png",
    ),
]


def load_font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size=size)


def wrap_text(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, max_width: int) -> str:
    words = text.split()
    lines: list[str] = []
    current: list[str] = []

    for word in words:
        trial = " ".join([*current, word]).strip()
        if draw.textlength(trial, font=font) <= max_width:
            current.append(word)
            continue

        if current:
            lines.append(" ".join(current))
        current = [word]

    if current:
        lines.append(" ".join(current))

    return "\n".join(lines)


def wrap_blocks(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, max_width: int) -> str:
    blocks = text.splitlines() or [text]
    wrapped = [wrap_text(draw, block, font, max_width) if block else "" for block in blocks]
    return "\n".join(wrapped)


def multiline_height(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, spacing: int) -> int:
    box = draw.multiline_textbbox((0, 0), text, font=font, spacing=spacing)
    return box[3] - box[1]


def fit_screenshot(image: Image.Image, max_size: tuple[int, int]) -> Image.Image:
    image.thumbnail(max_size, Image.Resampling.LANCZOS)
    return image


def prepare_screenshot(path: Path) -> Image.Image:
    image = cv2.imread(str(path), cv2.IMREAD_COLOR)
    if image is None:
        raise FileNotFoundError(path)

    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    _, binary = cv2.threshold(gray, 210, 255, cv2.THRESH_BINARY_INV)

    kernel = np.ones((7, 7), np.uint8)
    binary = cv2.morphologyEx(binary, cv2.MORPH_CLOSE, kernel, iterations=2)

    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    significant = [cv2.boundingRect(contour) for contour in contours if cv2.contourArea(contour) > 4_000]
    if not significant:
        raise RuntimeError(f"Could not isolate screenshot content in {path}")

    x1 = min(box[0] for box in significant)
    y1 = min(box[1] for box in significant)
    x2 = max(box[0] + box[2] for box in significant)
    y2 = max(box[1] + box[3] for box in significant)

    padding_x = 12
    padding_y = 10
    x1 = max(0, x1 - padding_x)
    x2 = min(image.shape[1], x2 + padding_x)
    y1 = max(0, y1 - padding_y)
    y2 = min(image.shape[0], y2 + padding_y)

    cropped = image[y1:y2, x1:x2]
    rgba = cv2.cvtColor(cropped, cv2.COLOR_BGR2RGBA)
    return Image.fromarray(rgba)


def render_slide(spec: SlideSpec) -> Image.Image:
    if spec.kind == "cover":
        return render_cover_slide(spec)

    canvas = Image.new("RGBA", CANVAS_SIZE, BACKGROUND)
    draw = ImageDraw.Draw(canvas)

    title_font = load_font(TITLE_FONT_PATH, 72)
    body_font = load_font(BODY_FONT_PATH, 38)
    meta_font = load_font(BODY_FONT_PATH, 26)

    left_margin = 84
    top_margin = 120
    text_width = 420

    wrapped_title = wrap_blocks(draw, spec.title, title_font, text_width)
    draw.multiline_text((left_margin, top_margin), wrapped_title, font=title_font, fill=TEXT_PRIMARY, spacing=6)

    wrapped_description = wrap_text(draw, spec.description, body_font, text_width)
    description_y = top_margin + multiline_height(draw, wrapped_title, title_font, 6) + 36
    draw.multiline_text(
        (left_margin, description_y),
        wrapped_description,
        font=body_font,
        fill=TEXT_SECONDARY,
        spacing=12,
    )

    divider_x = 520
    draw.line((divider_x, 108, divider_x, 1242), fill=(225, 223, 216), width=2)

    number_label = f"{spec.order:02d}"
    number_width = draw.textlength(number_label, font=meta_font)
    draw.text((980 - number_width, 88), number_label, font=meta_font, fill=TEXT_MUTED)

    screenshot = prepare_screenshot(MARKETING_DIR / spec.source)
    screenshot = fit_screenshot(screenshot, (450, 1040))
    screenshot_x = 596 + (430 - screenshot.width) // 2
    screenshot_y = 160 + (1030 - screenshot.height) // 2
    canvas.alpha_composite(screenshot, (screenshot_x, screenshot_y))

    return canvas.convert("RGB")


def render_cover_slide(spec: SlideSpec) -> Image.Image:
    canvas = Image.new("RGBA", CANVAS_SIZE, BACKGROUND)
    draw = ImageDraw.Draw(canvas)

    title_font = load_font(TITLE_FONT_PATH, 88)
    icon = Image.open(APP_ICON_PATH).convert("RGBA")
    icon.thumbnail((360, 360), Image.Resampling.LANCZOS)

    icon_x = (CANVAS_SIZE[0] - icon.width) // 2
    icon_y = 220
    canvas.alpha_composite(icon, (icon_x, icon_y))

    wrapped_title = wrap_blocks(draw, spec.title, title_font, 760)
    title_box = draw.multiline_textbbox((0, 0), wrapped_title, font=title_font, spacing=10)
    title_width = title_box[2] - title_box[0]
    title_x = (CANVAS_SIZE[0] - title_width) // 2
    title_y = icon_y + icon.height + 120
    draw.multiline_text((title_x, title_y), wrapped_title, font=title_font, fill=TEXT_PRIMARY, spacing=10, align="center")

    return canvas.convert("RGB")


def build_preview(images: Iterable[Image.Image]) -> Image.Image:
    thumbs = []
    for image in images:
        thumb = image.copy()
        thumb.thumbnail((320, 400), Image.Resampling.LANCZOS)
        thumbs.append(thumb)

    cols = 3
    rows = (len(thumbs) + cols - 1) // cols
    preview = Image.new("RGB", (cols * 360 + 40, rows * 440 + 40), (22, 26, 36))

    for index, thumb in enumerate(thumbs):
        col = index % cols
        row = index // cols
        x = 30 + col * 360 + (320 - thumb.width) // 2
        y = 30 + row * 440 + (400 - thumb.height) // 2
        preview.paste(thumb, (x, y))

    return preview


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    for old_file in OUTPUT_DIR.glob("*.png"):
        old_file.unlink()

    rendered: list[Image.Image] = []
    for spec in SLIDES:
        slide = render_slide(spec)
        rendered.append(slide)
        output_name = f"{spec.order:02d}_{spec.output_stem}.png"
        slide.save(OUTPUT_DIR / output_name, quality=95)

    preview = build_preview(rendered)
    preview.save(PREVIEW_PATH, quality=95)


if __name__ == "__main__":
    main()
