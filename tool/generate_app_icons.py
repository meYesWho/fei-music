#!/usr/bin/env python3
"""Render the original music mark and all platform icons. Requires Pillow."""
from pathlib import Path
import json
import math
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SIZE = 1024
NOTE = [
    ('M', 482, 342),
    ('C', 482, 322, 494, 306, 514, 302),
    ('L', 728, 254),
    ('C', 751, 249, 770, 266, 770, 289),
    ('L', 770, 402),
    ('C', 770, 421, 757, 438, 738, 443),
    ('L', 578, 478), ('L', 578, 666),
    ('C', 578, 733, 520, 785, 444, 785),
    ('C', 375, 785, 324, 747, 324, 695),
    ('C', 324, 640, 378, 596, 447, 596),
    ('C', 460, 596, 472, 598, 482, 601), ('Z',),
]
BARS = [(230, 448, 270, 552), (298, 400, 338, 592), (366, 452, 406, 540)]


def note_points():
    points = []
    current = (0, 0)
    for command in NOTE:
        kind, *values = command
        if kind in ('M', 'L'):
            current = tuple(values)
            points.append(current)
        elif kind == 'C':
            start = current
            for step in range(1, 41):
                t = step / 40
                points.append(tuple(
                    (1-t)**3 * start[i] + 3*(1-t)**2*t*values[i]
                    + 3*(1-t)*t*t*values[i+2] + t**3*values[i+4]
                    for i in (0, 1)
                ))
            current = tuple(values[-2:])
    return points


def glyph(monochrome=False):
    scale = 2
    result = Image.new('RGBA', (SIZE*scale, SIZE*scale))
    draw = ImageDraw.Draw(result)
    draw.polygon([(x*scale, y*scale) for x, y in note_points()], fill='white')
    for bar in BARS:
        draw.rounded_rectangle(tuple(v*scale for v in bar), radius=20*scale,
                               fill='white' if monochrome else '#8EF3FF')
    return result.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def background():
    result = Image.new('RGB', (SIZE, SIZE))
    pixels = result.load()
    top, bottom = (25, 157, 255), (64, 39, 202)
    for y in range(SIZE):
        for x in range(SIZE):
            t = min(1, max(0, .72*y/SIZE + .28*x/SIZE))
            glow = max(0, 1-math.hypot((x-170)/820, (y-100)/820))**2
            pixels[x, y] = tuple(round((top[i]*(1-t)+bottom[i]*t)*(1-.12*glow)
                                      + (79, 221, 255)[i]*.12*glow) for i in range(3))
    return result.convert('RGBA')


def write_png(image, path, size, opaque=False):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = image.resize((size, size), Image.Resampling.LANCZOS)
    if opaque:
        resized = resized.convert('RGB')
    resized.save(path, optimize=True)


def rounded(image, radius=220):
    mask = Image.new('L', image.size)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SIZE-1, SIZE-1), radius=radius, fill=255)
    result = image.copy()
    result.putalpha(mask)
    return result


def main():
    base = background()
    logo = Image.alpha_composite(base, glyph())
    write_png(logo, 'lib/assets/logo.png', SIZE, opaque=True)
    note_svg = ' '.join(cmd[0] + ' '.join(map(str, cmd[1:])) for cmd in NOTE)
    bars_svg = ''.join(f'<rect x="{x1}" y="{y1}" width="{x2-x1}" height="{y2-y1}" rx="20"/>'
                       for x1, y1, x2, y2 in BARS)
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
  <defs><linearGradient id="blue" x2="28%" y2="100%">
    <stop stop-color="#199DFF"/><stop offset="1" stop-color="#4027CA"/>
  </linearGradient></defs>
  <path fill="url(#blue)" d="M0 0h1024v1024H0z"/>
  <path fill="#FFF" d="{note_svg}"/>
  <g fill="#8EF3FF">{bars_svg}</g>
</svg>
'''
    (ROOT / 'lib/assets/app_icon.svg').write_text(svg)

    # Android adaptive foreground stays inside the guaranteed circular safe zone.
    foreground = Image.new('RGBA', (SIZE, SIZE))
    inset_glyph = glyph().resize((840, 840), Image.Resampling.LANCZOS)
    foreground.alpha_composite(inset_glyph, (92, 92))
    monochrome = Image.new('RGBA', (SIZE, SIZE))
    monochrome.alpha_composite(glyph(True).resize((840, 840), Image.Resampling.LANCZOS), (92, 92))
    legacy = rounded(logo)
    for density, px in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        folder = ROOT / f'android/app/src/main/res/mipmap-{density}'
        for name, image in [('ic_launcher', legacy), ('ic_launcher_round', logo),
                            ('ic_launcher_foreground', foreground)]:
            image.resize((round(px*2.25) if name.endswith('foreground') else px,)*2,
                         Image.Resampling.LANCZOS).save(folder / f'{name}.webp', lossless=True)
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
        write_png(logo, f'web/icons/Icon-maskable-{size}.png', size, opaque=True)
    write_png(legacy, 'web/favicon.png', 64)
    print('Updated source mark and Android, iOS, macOS, Windows and Web icons.')


if __name__ == '__main__':
    main()
