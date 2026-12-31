"""Rebuild the HUD sheet and its inline cuts with Pillow and Noto Sans SC VF.

Run after changing HUD labels. Players need only the generated PNG and Luau.
"""
import argparse
import re
import string
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / 'scripts/lib/traffic_plow_core.luau'
SHEET = ROOT / 'scripts/traffic_plow/hud.png'
START, END = '-- BEGIN HUD CUTS', '-- END HUD CUTS'


def render(text, font, hero):
    # Leave space around each sprite for the shadow, shear and bilinear sampling.
    width = round(font.getlength(text))
    height, pad = (136, 18) if hero else (52, 7)
    mask = Image.new('L', (width + pad * 2, height))
    pen = ImageDraw.Draw(mask)
    _, top, _, bottom = font.getbbox(text)
    if hero:
        top, bottom = font.getbbox('0')[1::2]
    if not hero and text.isascii():
        top, bottom = font.getbbox('H')[1::2]
    offset = 10 if hero and text == ',' else 2
    pen.text((pad, (height - bottom - top) // 2 - offset), text, font=font, fill=255,
             stroke_width=int(hero))
    if hero:
        width = round(width * .69)
        mask = mask.resize((width + pad * 2, height), Image.Resampling.LANCZOS)
        mask = mask.transform(mask.size, Image.Transform.AFFINE, (1, .185, -12, 0, 1, 0),
                              resample=Image.Resampling.BICUBIC)
    edge = mask.filter(ImageFilter.MaxFilter(5))
    shadow = Image.new('L', mask.size)
    shadow.paste(edge, (0, 4 if hero else 2))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3 if hero else 2))
    result = Image.new('RGBA', mask.size)
    result.putalpha(shadow.point(lambda x: x * .86))
    result.paste((0, 0, 0, 110), mask=edge)
    result.paste((255, 255, 255, 255), mask=mask)
    return result, width


def build(path):
    source = CORE.read_text(encoding='utf-8')
    before, rest = source.split(START)
    _, after = rest.split(END)
    labels = before[before.index('local CUSTOM'):]+after[:after.index('function Plow.start')]
    # Entire Chinese labels use a single draw call. Numbers and shortcuts compose at run time.
    tokens = set(re.findall(r'[\u4e00-\u9fff，]+', labels))
    tokens.update(string.ascii_uppercase + 'trlihfkmsx' + string.digits + '+-.,/:\\')
    help_block = labels[labels.index('local HELP ='):labels.index('local function pageRows')]
    tokens.update(re.findall(r",'([A-Z0-9 +/]+)'", help_block))
    tokens.update(re.findall(r'[A-Z]{5,}', ' '.join(re.findall(r"'([^'\n]+)'", labels.replace(help_block, '')))))
    # Draw frequent score components in one call each. Retain individual digits for arbitrary values.
    tokens.update(f'+{n}' for n in (100, 150, 200, 250, 300, 350, 400, 500))
    for count, bonus in ((3, 100), (5, 250), (10, 500)):
        tokens.update(f'{prefix} x{count} +{bonus}' for prefix in ('下档', 'NEXT'))
    heroes = list('0123456789,.x') + [f'x{n}.0' for n in range(1, 6)]
    heroes.extend(f'{n * 100:,}' for n in range(1, 6))
    sheet = Image.new('RGBA', (2048, 2048))
    entries = []
    y = 0
    for hero, size, weight, words in ((True, 110, 900, heroes), (False, 36, 800, sorted(tokens))):
        font = ImageFont.truetype(str(path), size)
        font.set_variation_by_axes([weight])
        # Fit short labels into the gaps after long translations, keeping the first-row logo clear.
        rows = []
        sprites = [(token, *render(token, font, hero)) for token in words]
        for token, glyph, advance in sorted(sprites, key=lambda item: -item[1].width):
            for row, x in enumerate(rows):
                if x + glyph.width <= (1920 if hero and row == 0 else sheet.width):
                    break
            else:
                row, x = len(rows), 0
                rows.append(0)
            top = y + row * glyph.height
            assert top + glyph.height <= sheet.height and glyph.width <= sheet.width, token
            sheet.paste(glyph, (x, top))
            key = ('#' if hero else '') + token
            entries.append(f'[{key!r}]={{{x},{top},{advance}}},')
            rows[row] += glyph.width
        y += len(rows) * glyph.height
    # Original twin-chevron road mark. Reserve the right edge of the numeral row.
    mark = Image.new('RGBA', (384, 384))
    pen = ImageDraw.Draw(mark)
    for offset in (0, 38):
        pen.polygon([(4*(a+offset), b*4) for a, b in [(3,12),(25,12),(51,48),(25,84),(3,84),(29,48)]],
                    fill=(255,255,255,255))
    sheet.paste(mark.resize((96,96),Image.Resampling.LANCZOS),(1920,16))
    SHEET.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SHEET, optimize=True)
    lines = ['local GLYPHS = {']
    for i in range(0, len(entries), 4):
        lines.append('    ' + ' '.join(entries[i:i+4]))
    lines.append('}')
    CORE.write_text(before + START + '\n' + '\n'.join(lines) + '\n' + END + after,
                    encoding='utf-8', newline='\n')
    print(f'{len(entries)} sprite cuts, {y}/2048 rows, {SHEET.stat().st_size} bytes')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('font', type=Path, nargs='?', default=Path('C:/Windows/Fonts/NotoSansSC-VF.ttf'))
    build(parser.parse_args().font)
