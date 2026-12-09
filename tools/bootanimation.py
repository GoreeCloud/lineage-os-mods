"""Build a standalone Android boot animation asset, NOT a flashable recovery ZIP."""
import argparse
import pathlib
import struct
import zipfile
import zlib

WIDTH, HEIGHT, FPS, FRAMES = 720, 1600, 12, 12
BG = bytes((12, 20, 35))
FG = bytes((71, 205, 218))
DIM = bytes((29, 53, 75))

def chunk(kind, data):
    return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data)&0xffffffff)

def frame(index):
    rows = bytearray()
    for y in range(HEIGHT):
        row = bytearray(BG * WIDTH)
        # Original geometric cloud mark: three overlapping rectangular lobes,
        # plus a discrete rotating progress bar, no third-party artwork.
        for x1,x2,y1,y2 in ((264,456,752,812),(304,416,692,752),(236,300,732,792),(420,484,732,792)):
            if y1 <= y < y2:
                row[x1*3:x2*3] = FG * (x2-x1)
        if 880 <= y < 890:
            for i in range(FRAMES):
                x = 240 + i*20
                row[x*3:(x+12)*3] = (FG if i == index else DIM)*12
        rows.extend(b"\x00"+row)
    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",WIDTH,HEIGHT,8,2,0,0,0))
            +chunk(b"IDAT",zlib.compress(rows,9))+chunk(b"IEND",b""))

def write_entry(z,name,data):
    info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0))
    info.compress_type=zipfile.ZIP_STORED
    info.external_attr=0o100644<<16
    z.writestr(info,data)

def build(target):
    with target.open("xb") as out, zipfile.ZipFile(out,"w") as z:
        write_entry(z,"desc.txt",f"{WIDTH} {HEIGHT} {FPS}\np 0 0 part0\n".encode())
        for i in range(FRAMES):
            write_entry(z,f"part0/{i:04d}.png",frame(i))

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("output",type=pathlib.Path)
    args=p.parse_args()
    build(args.output)
    print("Development asset generated. Do not flash it in recovery.")

if __name__ == "__main__":
    main()
