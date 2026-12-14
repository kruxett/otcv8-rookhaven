"""Validate the approved wall pattern files against the ordered sprite manifest."""
import json
from pathlib import Path
from PIL import Image

def main():
    root = Path(__file__).resolve().parent
    records = json.loads((root / "items.json").read_text())
    expected = set()
    for sid, _, frames, name in records:
        if sid in range(12894, 12899):
            continue
        index = sid - 12879 if sid < 12891 else {12891: 14, 12892: 12, 12893: 13, 12899: 15}[sid]
        for pattern, _ in enumerate(frames):
            suffix = f"-{pattern}" if pattern else ""
            file = root / "art" / f"v{index}{suffix}.png"
            expected.add(file)
            with Image.open(file) as im:
                assert im.size == (32, 32) and im.mode == "RGBA", file
                assert set(im.getchannel("A").tobytes()) == {0, 255}, file
    assert set((root / "art").glob("*.png")) == expected
    print(f"Checked {len(expected)} wall variants")

if __name__ == "__main__":
    main()
