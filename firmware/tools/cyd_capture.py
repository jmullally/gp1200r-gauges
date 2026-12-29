"""Pull exact screen captures from the dash firmware over USB serial.

Usage: python cyd_capture.py COM3 out_dir 5 40 50 66
Each number freezes the demo at that many seconds and saves out_dir/t<seconds>.png.
Needs pyserial. The demo resumes when it finishes. Works with the CYD and the Qualia.
"""
import os
import struct
import sys
import time
import zlib

import serial
from serial.tools import list_ports


def write_png(path, w, h, rgb):
    def chunk(tag, data):
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))
    raw = b"".join(b"\0" + bytes(rgb[y * w * 3:(y + 1) * w * 3]) for y in range(h))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw)))
        f.write(chunk(b"IEND", b""))


def read_line(port):
    line = port.readline()
    if not line:
        raise TimeoutError("no reply from the board")
    return line.decode(errors="replace").strip()


def capture(port):
    port.reset_input_buffer()
    port.write(b"s\n")
    while True:
        line = read_line(port)
        if line.startswith("CAPTURE"):
            _, w, h = line.split()
            w, h = int(w), int(h)
            break
    rgb = bytearray(w * h * 3)
    while True:
        line = read_line(port)
        if line == "DONE":
            return w, h, rgb
        if not line.startswith("RECT"):
            continue
        x0, y0, rw, rh = map(int, line.split()[1:])
        px = port.read(rw * rh * 2)
        for row in range(rh):
            for col in range(rw):
                v = px[(row * rw + col) * 2] | px[(row * rw + col) * 2 + 1] << 8
                i = ((y0 + row) * w + x0 + col) * 3
                rgb[i] = (v >> 8 & 0xF8) | (v >> 13)
                rgb[i + 1] = (v >> 3 & 0xFC) | (v >> 9 & 3)
                rgb[i + 2] = (v << 3 & 0xF8) | (v >> 2 & 7)


def main():
    name, out_dir, times = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(out_dir, exist_ok=True)
    port = serial.Serial()
    port.port, port.baudrate, port.timeout = name, 921600, 10
    # Opening the port must not reset the CYD, so both lines stay off. The Qualia's
    # built-in USB (Adafruit's vendor ID) only sends data while DTR is on.
    usb_id = next((p.vid for p in list_ports.comports() if p.device == name), None)
    port.dtr = usb_id == 0x239A
    port.rts = False
    port.open()
    time.sleep(0.2)
    port.reset_input_buffer()
    port.write(b"i\n")
    print(read_line(port))
    for t in times:
        port.write(f"f {t}\n".encode())
        time.sleep(0.6)
        w, h, rgb = capture(port)
        path = os.path.join(out_dir, f"t{t}.png")
        write_png(path, w, h, rgb)
        print("saved", path)
    port.write(b"r\n")
    port.close()


if __name__ == "__main__":
    main()
