#!/usr/bin/env python3
"""Generate platform icons from lib/assets/logo.png. Requires Pillow."""
from pathlib import Path
import base64
import json
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SIZE = 1024
BACKGROUND = '#FFF8ED'


def write_png(image, path, size, opaque=False):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = image.resize((size, size), Image.Resampling.LANCZOS)
    if opaque:
        resized = resized.convert('RGB')
    resized.save(path, optimize=True)


def masked(image, circle=False):
    mask = Image.new('L', image.size)
    draw = ImageDraw.Draw(mask)
    if circle:
        draw.ellipse((0, 0, SIZE - 1, SIZE - 1), fill=255)
    else:
        draw.rounded_rectangle((0, 0, SIZE - 1, SIZE - 1), radius=220, fill=255)
    result = image.copy()
    result.putalpha(mask)
    return result


def safe_artwork(logo, size=640):
    """Keep the artwork inside Android's guaranteed adaptive-icon safe area."""
    result = Image.new('RGBA', (SIZE, SIZE), BACKGROUND)
    artwork = masked(logo, circle=True).resize((size, size), Image.Resampling.LANCZOS)
    result.alpha_composite(artwork, ((SIZE - size) // 2,) * 2)
    return result


def main():
    source = ROOT / 'lib/assets/logo.png'
    logo = Image.open(source).convert('RGBA').resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    # Keep the optional SVG representation in sync with the canonical artwork.
    encoded = base64.b64encode(source.read_bytes()).decode('ascii')
    (ROOT / 'lib/assets/app_icon.svg').write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">'
        f'<image width="1024" height="1024" href="data:image/png;base64,{encoded}"/>'
        '</svg>\n'
    )
    legacy = masked(logo)
    round_icon = masked(logo, circle=True)
    foreground = safe_artwork(logo)
    # A simple music-note silhouette remains legible in Android themed icons.
    monochrome = Image.new('RGBA', (SIZE, SIZE))
    draw = ImageDraw.Draw(monochrome)
    draw.rounded_rectangle((432, 310, 488, 654), radius=20, fill='white')
    draw.rounded_rectangle((620, 272, 676, 616), radius=20, fill='white')
    draw.polygon([(432, 310), (676, 272), (676, 366), (432, 404)], fill='white')
    draw.ellipse((304, 584, 488, 728), fill='white')
    draw.ellipse((492, 546, 676, 690), fill='white')
    for density, px in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        folder = ROOT / f'android/app/src/main/res/mipmap-{density}'
        for name, image in [('ic_launcher', legacy), ('ic_launcher_round', round_icon),
                            ('ic_launcher_foreground', foreground)]:
            dimension = round(px * 2.25) if name.endswith('foreground') else px
            image.resize((dimension,) * 2, Image.Resampling.LANCZOS).save(
                folder / f'{name}.webp', lossless=True)
    write_png(monochrome, 'android/app/src/main/res/drawable/ic_launcher_monochrome.png', 432)
    write_png(logo, 'android/app/src/main/ic_launcher-playstore.png', 512, opaque=True)
    for platform in ('ios', 'macos'):
        folder = ROOT / f'{platform}/Runner/Assets.xcassets/AppIcon.appiconset'
        contents = json.loads((folder / 'Contents.json').read_text())
        for item in contents['images']:
            size = round(float(item['size'].split('x')[0]) * float(item['scale'][:-1]))
            write_png(logo if platform == 'ios' else legacy,
                      (folder / item['filename']).relative_to(ROOT), size, opaque=platform == 'ios')
    legacy.save(ROOT / 'windows/runner/resources/app_icon.ico',
                sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
    for size in (192, 512):
        write_png(legacy, f'web/icons/Icon-{size}.png', size)
        write_png(safe_artwork(logo, size=800), f'web/icons/Icon-maskable-{size}.png', size, opaque=True)
    write_png(legacy, 'web/favicon.png', 64)
    print('Updated Android, iOS, macOS, Windows and Web icons from logo.png.')


if __name__ == '__main__':
    main()
