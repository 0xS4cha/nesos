import sys
from pathlib import Path

from PIL import Image

source, target = Path(sys.argv[1]), Path(sys.argv[2])
width = int(sys.argv[3]) if len(sys.argv) > 3 else 1520
fps = 30

frames = []
for path in sorted(source.glob("*.png")):
    image = Image.open(path).convert("RGB")
    if image.width != width:
        image = image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)
    frames.append(image)

frames[0].save(
    target,
    save_all=True,
    append_images=frames[1:],
    duration=round(1000 / fps),
    loop=0,
    quality=82,
    method=6,
)
print(f"{target}: {len(frames)} frames, {target.stat().st_size / 1_000_000:.2f} MB")
