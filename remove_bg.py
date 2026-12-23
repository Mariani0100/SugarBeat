from collections import deque
from PIL import Image

path = "assets/icon/app_icon.png"
img = Image.open(path).convert("RGBA")
w, h = img.size
px = img.load()

def is_near_white(r, g, b, a, threshold=235):
    return a > 0 and r >= threshold and g >= threshold and b >= threshold

visited = set()
queue = deque()

# Seed flood-fill from all 4 outer edges
for x in range(w):
    for y in (0, h - 1):
        if is_near_white(*px[x, y]):
            visited.add((x, y))
            queue.append((x, y))
for y in range(h):
    for x in (0, w - 1):
        if (x, y) not in visited and is_near_white(*px[x, y]):
            visited.add((x, y))
            queue.append((x, y))

while queue:
    cx, cy = queue.popleft()
    r, g, b, _ = px[cx, cy]
    px[cx, cy] = (r, g, b, 0)  # Make exterior background transparent
    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
        if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in visited:
            if is_near_white(*px[nx, ny]):
                visited.add((nx, ny))
                queue.append((nx, ny))

# Soften 1px fringe bordering the removed background
for x, y in list(visited):
    for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
        if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in visited:
            r, g, b, a = px[nx, ny]
            lum = (r + g + b) / 3
            if lum > 200 and a > 0:
                new_alpha = int(a * max(0.0, (255 - lum) / 55.0))
                px[nx, ny] = (r, g, b, new_alpha)

img.save(path, "PNG")
print("Done! Transparent background saved to", path)