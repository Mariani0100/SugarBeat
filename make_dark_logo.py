from PIL import Image

src = "assets/icon/app_icon.png"
dst = "assets/icon/app_icon_dark.png"

img = Image.open(src).convert("RGBA")
w, h = img.size
px = img.load()

# 1. Strip 2px of opaque/semi-opaque white anti-aliased fringe bordering transparency
for _ in range(2):
    to_clear = []
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            lum = (r + g + b) / 3.0
            sat = max(r, g, b) - min(r, g, b)
            # Only target bright, low-saturation fringe touching transparent pixels
            if lum > 145 and sat < 65:
                touches_transparent = False
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h:
                            if px[nx, ny][3] < 80:
                                touches_transparent = True
                                break
                    if touches_transparent:
                        break
                if touches_transparent:
                    to_clear.append((x, y))
    for x, y in to_clear:
        r, g, b, _ = px[x, y]
        px[x, y] = (r, g, b, 0)

# 2. Lift dark navy/grey pixels so they are crisp on #0B0826 while preserving pink/purple/red
for y in range(h):
    y_ratio = y / float(h)
    for x in range(w):
        r, g, b, a = px[x, y]
        if a == 0:
            continue

        lum = (r + g + b) / 3.0

        # Tagline ("Your Health. Your Rhythm.") at bottom
        if y_ratio >= 0.84:
            px[x, y] = (205, 212, 235, a)
        # Wordmark ("SugarBeat")
        elif y_ratio >= 0.62:
            # Keep rose/purple letters ("Beat") vibrant; turn dark navy ("Sugar") crisp white-lavender
            if r < 115 and b >= r:
                t = max(0.0, min(1.0, (115 - r) / 95.0))
                nr = int(r + (248 - r) * t)
                ng = int(g + (246 - g) * t)
                nb = int(b + (255 - b) * t)
                px[x, y] = (nr, ng, nb, a)
            elif lum < 140:
                px[x, y] = (min(255, r + 90), min(255, g + 80), min(255, b + 95), a)
        # Heart + ECG + Blood drop emblem
        else:
            # Smoothly lift only the dark-navy left half of the heart/swoosh
            if r < 105 and g < 85 and b > r:
                t = max(0.0, min(1.0, (105 - r) / 85.0))
                nr = int(r + (126 - r) * t)
                ng = int(g + (112 - g) * t)
                nb = int(b + (245 - b) * t)
                px[x, y] = (nr, ng, nb, a)

img.save(dst, "PNG")
print("Saved clean dark mode logo to", dst)