"""Original offline assets; no third-party images, samples, or dependencies."""
import io
import struct
import wave
import zlib
from tools.bootanimation import chunk

WIDTH, HEIGHT = 1080, 2400
PALETTES = {
    "midnight": ((11, 19, 33), (24, 74, 91), (58, 166, 178)),
    "daylight": ((225, 239, 242), (153, 199, 205), (43, 112, 125)),
}

def wallpaper(theme):
    top, bottom, accent = PALETTES[theme]
    rows = bytearray()
    # Quiet geometric bands; no text, photos or external artwork.
    for y in range(HEIGHT):
        base = tuple((a*(HEIGHT-1-y)+b*y)//(HEIGHT-1) for a,b in zip(top,bottom))
        row = bytearray(bytes(base)*WIDTH)
        left = max(0, min(WIDTH, (y-1150)//2))
        right = min(WIDTH,left+200)
        if y > 1150:
            shade = bytes((a*3+b)//4 for a,b in zip(base,accent))
            row[left*3:right*3] = shade*(right-left)
        rows.extend(b"\0"+row)
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR",struct.pack(">IIBBBBB",WIDTH,HEIGHT,8,2,0,0,0)) +
            chunk(b"IDAT",zlib.compress(rows,9)) + chunk(b"IEND",b""))

def notification():
    # Original two-note triangle-wave chime, integer-only synthesis.
    rate = 24000
    samples = bytearray()
    for frequency in (523,659):
        length = rate*180//1000
        for i in range(length):
            phase = (i*frequency*65536//rate)%65536
            triangle = 32767-2*abs(phase-32768)
            envelope = min(1000,i*1000//240,(length-1-i)*1000//960)
            samples.extend(struct.pack("<h",triangle*envelope//4000))
        samples.extend(b"\0\0"*(rate*35//1000))
    out = io.BytesIO()
    with wave.open(out,"wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(samples)
    return out.getvalue()
