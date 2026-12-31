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
    height, pad = (136, 18) if hero else (76, 10)
    mask = Image.new('L', (width + pad * 2, height))
    pen = ImageDraw.Draw(mask)
    _, top, _, bottom = font.getbbox(text)
    if hero and text in ',.x':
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
    tokens.update(re.findall(r'[A-Z]{5,}', ' '.join(re.findall(r"'([^'\n]+)'", labels))))
    sheet = Image.new('RGBA', (2048, 2048))
    entries = []
    for hero, size, weight, words in ((True, 110, 900, '0123456789,.x'), (False, 52, 800, sorted(tokens))):
        font = ImageFont.truetype(str(path), size)
        font.set_variation_by_axes([weight])
        x, y = 0, 0 if hero else 136
        for token in words:
            glyph, advance = render(token, font, hero)
            if x + glyph.width > sheet.width:
                assert not hero
                x, y = 0, y + glyph.height
            assert y + glyph.height <= sheet.height and glyph.width <= sheet.width, token
            sheet.paste(glyph, (x, y))
            key = ('#' if hero else '') + token
            entries.append(f'[{key!r}]={{{x},{y},{advance}}},')
            x += glyph.width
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
    print(f'{len(entries)} sprite cuts, {y+76}/2048 rows, {SHEET.stat().st_size} bytes')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('font', type=Path, nargs='?', default=Path('C:/Windows/Fonts/NotoSansSC-VF.ttf'))
    build(parser.parse_args().font)
