import zlib, struct, math

def create_png(path, width=1024, height=1024):
    rows = []
    for y in range(height):
        row = b'\x00'
        for x in range(width):
            r, g, b = 30, 58, 138  # Deep Blue background
            dx, dy = x - width // 2, y - height // 2
            dist = math.sqrt(dx * dx + dy * dy)

            # Outer white ring
            if 400 < dist < 460:
                r, g, b = 255, 255, 255
            # Red inner circle
            elif dist <= 360:
                r, g, b = 239, 68, 68
            # White 'M' shape in center
            if dist <= 320:
                # M shape
                if (dx > -160 and dx < -100 and dy > -120 and dy < 120) or \
                   (dx > 100 and dx < 160 and dy > -120 and dy < 120) or \
                   (dx >= -100 and dx < 0 and dy > -120 + (dx + 100)*1.2 and dy < -120 + (dx + 100)*1.2 + 80) or \
                   (dx >= 0 and dx <= 100 and dy > -120 + (100 - dx)*1.2 and dy < -120 + (100 - dx)*1.2 + 80):
                    r, g, b = 255, 255, 255

            row += bytes((r, g, b, 255))
        rows.append(row)
    raw_data = b''.join(rows)

    def chunk(t, data):
        c = struct.pack('>I', len(data)) + t + data
        c += struct.pack('>I', zlib.crc32(t + data) & 0xffffffff)
        return c

    ihdr = struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)
    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', ihdr)
    png += chunk(b'IDAT', zlib.compress(raw_data, 9))
    png += chunk(b'IEND', b'')

    with open(path, 'wb') as f:
        f.write(png)

create_png('D:/CODE/MotoCare/assets/icon/app_icon.png')
print("Icon generated successfully.")
