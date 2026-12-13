import zlib, struct, math
rows = []
for y in range(1024):
    row = b'\x00'
    for x in range(1024):
        r, g, b = 30, 58, 138
        dx, dy = x - 512, y - 512
        dist = math.sqrt(dx*dx + dy*dy)
        if 400 < dist < 460: r, g, b = 255, 255, 255
        elif dist <= 360: r, g, b = 239, 68, 68
        if dist <= 320 and ((dx > -160 and dx < -100 and dy > -120 and dy < 120) or (dx > 100 and dx < 160 and dy > -120 and dy < 120) or (dx >= -100 and dx < 0 and dy > -120 + (dx + 100)*1.2 and dy < -120 + (dx + 100)*1.2 + 80) or (dx >= 0 and dx <= 100 and dy > -120 + (100 - dx)*1.2 and dy < -120 + (100 - dx)*1.2 + 80)):
            r, g, b = 255, 255, 255
        row += bytes((r, g, b, 255))
    rows.append(row)
raw_data = b''.join(rows)
def chunk(t, data):
    c = struct.pack('>I', len(data)) + t + data
    c += struct.pack('>I', zlib.crc32(t + data) & 0xffffffff)
    return c
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 1024, 1024, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw_data, 9)) + chunk(b'IEND', b'')
open('D:/CODE/MotoCare/assets/icon/app_icon.png', 'wb').write(png)
print('OK')