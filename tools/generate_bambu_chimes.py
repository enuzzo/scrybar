"""Generate the four original 16 kHz mono signed little-endian PCM cues."""
import array
import math
from pathlib import Path
import sys

OUTPUT = Path(__file__).resolve().parents[1] / "src" / "chimes"
RATE = 16000
# Each note is MIDI pitch, duration in ms, then rest in ms.
SCORES = {
    "start": [(72, 115, 32), (79, 190, 0)],
    "half": [(72, 85, 18), (76, 85, 18), (79, 165, 0)],
    "ten": [(79, 120, 125), (81, 145, 0)],
    "finish": [(72, 85, 12), (76, 88, 12), (79, 100, 14), (84, 240, 0)],
}
for name, notes in SCORES.items():
    pcm = array.array("h")
    for pitch, duration, rest in notes:
        frames = RATE * duration // 1000
        step = 2 * math.pi * 440 * 2 ** ((pitch - 69) / 12) / RATE
        for i in range(frames):
            envelope = min(1, i / 110, (frames - 1 - i) / 450) * math.exp(-1.15 * i / frames)
            tone = math.sin(step * i) + 0.18 * math.sin(2 * step * i)
            pcm.append(round(22000 * envelope * tone))
        pcm.extend([0] * (RATE * rest // 1000))
    if sys.byteorder != "little":
        pcm.byteswap()
    (OUTPUT / f"{name}.pcm").write_bytes(pcm.tobytes())
