"""Draw the app icon in every size: the corner square of a QR code in the three colors, with a check mark.

Usage: make_icon.py
"""
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

folder = Path(__file__).resolve().parent.parent / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
S = 2048  # Drawn at twice the largest size.
INK = '#14204A'


def ring(dx, dy, color):
    """One channel: white paper with the square printed in its color, a little out of place."""
    layer = Image.new('RGB', (S, S), 'white')
    draw = ImageDraw.Draw(layer)
    x, y, size, line = S * .16 + dx, S * .16 + dy, S * .68, S * .115
    draw.rounded_rectangle((x, y, x + size, y + size), S * .15, fill=color)
    draw.rounded_rectangle((x + line, y + line, x + size - line, y + size - line), S * .05, fill='white')
    return layer


d = S * .042
icon = ring(-d, -d, '#FF4A3D')
for layer in (ring(d, -d * .2, '#25C063'), ring(-d * .2, d, '#2F7BFF')):
    icon = ImageChops.multiply(icon, layer)
draw = ImageDraw.Draw(icon)
c, h = S / 2, S * .165
draw.rounded_rectangle((c - h, c - h, c + h, c + h), S * .05, fill=INK)
points = [(c - S * .085, c + S * .005), (c - S * .022, c + S * .068), (c + S * .09, c - S * .062)]
width = S * .045
draw.line(points, fill='white', width=round(width), joint='curve')
for x, y in points:
    draw.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill='white')
for image in json.loads((folder / 'Contents.json').read_text())['images']:
    size = round(float(image['size'].split('x')[0]) * int(image['scale'][0]))
    icon.resize((size, size), Image.LANCZOS).save(folder / image['filename'])
