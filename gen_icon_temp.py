import zlib, struct, math

def create_png(path, width=512, height=512):
    raw = b''
    rows = []
    for y in range(height):
        row = b'\x00'
        for x in range(width):
            r, g, b = 30, 58, 138  # Deep Blue background
            dx = x - width // 2
            dy = y - height // 2
            dist = math.sqrt(dx * dx + dy * dy)
            
            # Outer white ring
            if 200 < dist < 230:
                r, g, b = 255, 255, 255
            # Red inner circle
            elif dist <= 180:
                r, g, b = 239, 68, 68
            # White 'M' shape in center
            if dist <= 160:
                # M shape
                if (dx > -80 and dx < -50 and dy > -60 and dy < 60) or \
                   (dx > 50 and dx < 80 and dy > -60 and dy < 60) or \
                   (dx >= -50 and dx < 0 and dy > -60 + (dx + 50)*1.2 and dy < -60 + (dx + 50)*1.2 + 40) or \
                   (dx >= 0 and dx <= 50 and dy > -60 + (50 - dx)*1.2 and dy < -60 + (50 - dx)*1.2 + 40):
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

create_png(r'D:\CODE\MotoCare\assets\icon\app_icon.png')
print("Icon generated successfully.")