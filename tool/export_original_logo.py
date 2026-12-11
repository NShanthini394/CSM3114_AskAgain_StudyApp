"""Export the existing Android logo paths without redesigning the artwork."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'output' / 'branding'
OUT.mkdir(parents=True, exist_ok=True)
SIZE, SCALE = 1024, 64

def book(left=True):
    if left:
        points = [(7, 13)]
        curves = [((7, 13), (16, 10), (23, 15))]
        end = (23, 37)
        second = ((23, 37), (16, 32), (7, 34))
    else:
        points = [(25, 15)]
        curves = [((25, 15), (32, 10), (41, 13))]
        end = (41, 34)
        second = ((41, 34), (32, 32), (25, 37))
    def quadratic(a, b, c):
        return [tuple((1-t)**2*a[k]+2*(1-t)*t*b[k]+t*t*c[k]
                      for k in (0, 1)) for t in [i/80 for i in range(81)]]
    points += quadratic(*curves[0]) + [end] + quadratic(*second)
    return [(round(x*SCALE), round(y*SCALE)) for x, y in points]

for rounded, name in [(True, 'AskAgain_Default_Logo.png'),
                      (False, 'AskAgain_Default_App_Icon.png')]:
    im = Image.new('RGBA', (48*SCALE, 48*SCALE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)
    if rounded:
        # Native splash_icon.xml uses quadratic corners, not circular arcs.
        points = []
        for a, b, c in [((36,0),(48,0),(48,12)),
                        ((48,36),(48,48),(36,48)),
                        ((12,48),(0,48),(0,36)),
                        ((0,12),(0,0),(12,0))]:
            for i in range(81):
                t=i/80
                points.append(tuple(round(((1-t)**2*a[k]+2*(1-t)*t*b[k]+t*t*c[k])*SCALE)
                                    for k in (0,1)))
        draw.polygon(points, fill='#3657D6')
    else:
        draw.rectangle((0,0,48*SCALE,48*SCALE), fill='#3657D6')
    draw.polygon(book(True), fill='#FFFFFF')
    draw.polygon(book(False), fill='#9DEAE2')
    draw.polygon([(int(x*SCALE),int(y*SCALE)) for x,y in
                  [(32,11),(37,11),(37,24),(34.5,22),(32,24)]], fill='#C5192D')
    im.resize((SIZE,SIZE), Image.Resampling.LANCZOS).save(OUT / name)
    print(OUT / name)
