#!/usr/bin/env python3
"""Apply the local grayscale palette and Mononoki font to Zen userstyles."""

from pathlib import Path
import re


ROOT = Path(__file__).resolve().parent.parent
STYLES = ROOT / "dotfiles/zen/userstyles"
HEX_COLOR = re.compile(r"#([0-9a-fA-F]{3,8})(?![0-9a-fA-F])")
RGB_COLOR = re.compile(r"\b(rgba?)\(([^)]*)\)", re.IGNORECASE)
HSL_COLOR = re.compile(r"\b(hsla?)\(([^)]*)\)", re.IGNORECASE)
BARE_TRIPLE_COLOR = re.compile(r"(--[\w-]+:\s*)(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(\s*;)")


def grayscale_hex(match: re.Match[str]) -> str:
    digits = match.group(1)
    if len(digits) in (3, 4):
        values = [int(char * 2, 16) for char in digits]
    elif len(digits) in (6, 8):
        values = [int(digits[index:index + 2], 16) for index in range(0, len(digits), 2)]
    else:
        return match.group(0)

    gray = round(0.2126 * values[0] + 0.7152 * values[1] + 0.0722 * values[2])
    result = f"#{gray:02x}{gray:02x}{gray:02x}"
    if len(values) == 4:
        result += f"{values[3]:02x}"
    return result


def grayscale_rgb(match: re.Match[str]) -> str:
    parts = [part for part in re.split(r"\s*,\s*|\s*/\s*|\s+", match.group(2).strip()) if part]
    if len(parts) not in (3, 4):
        return match.group(0)

    channels = []
    for part in parts[:3]:
        try:
            channels.append(float(part.rstrip("%")) * (2.55 if part.endswith("%") else 1))
        except ValueError:
            return match.group(0)

    gray = round(0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2])
    if len(parts) == 4:
        return f"rgba({gray}, {gray}, {gray}, {parts[3]})"
    return f"rgb({gray}, {gray}, {gray})"


def grayscale_hsl(match: re.Match[str]) -> str:
    parts = match.group(2).strip().split("/", 1)
    channels = [part.strip() for part in re.split(r"\s*,\s*|\s+", parts[0]) if part.strip()]
    alpha = parts[1].strip() if len(parts) == 2 else None
    if len(channels) == 4:
        alpha = channels.pop()
    if len(channels) != 3:
        return match.group(0)

    if alpha is not None:
        return f"hsla({channels[0]}, 0%, {channels[2]}, {alpha})"
    return f"hsl({channels[0]}, 0%, {channels[2]})"


def grayscale_bare_triple(match: re.Match[str]) -> str:
    values = [int(match.group(index)) for index in (2, 3, 4)]
    if max(values) > 255:
        return match.group(0)
    gray = round(0.2126 * values[0] + 0.7152 * values[1] + 0.0722 * values[2])
    return f"{match.group(1)}{gray},{gray},{gray}{match.group(5)}"


def main() -> None:
    targets = [
        *STYLES.glob("*.css"),
        ROOT / "dotfiles/config/equibop/quickCss.css",
        ROOT / "dotfiles/zen/zen-userChrome.css",
        ROOT / "dotfiles/zen/zen-userContent.css",
    ]
    for path in sorted(targets):
        text = path.read_text()
        text = HEX_COLOR.sub(grayscale_hex, text)
        text = RGB_COLOR.sub(grayscale_rgb, text)
        text = HSL_COLOR.sub(grayscale_hsl, text)
        text = BARE_TRIPLE_COLOR.sub(grayscale_bare_triple, text)
        text = re.sub(
            r"(?im)^(\s*(?:--[\w-]+|[\w-]+)\s*:\s*)(?:red|blue)(\s*!important)?\s*;",
            r"\1#808080\2;",
            text,
        )
        text = re.sub(r"\bInter SemiBold\b", "Mononoki Nerd Font", text)
        text = re.sub(r"\bInter\b", "Mononoki Nerd Font", text)
        text = re.sub(r"\bManrope\b", "Mononoki Nerd Font", text)
        path.write_text(text)


if __name__ == "__main__":
    main()
