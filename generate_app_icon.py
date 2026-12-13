import zlib, struct, math

def create_png(path, width=512, height=512):
    raw = b''
    rows = []
    for y in range(height):
        row = b'\x00' # Filter type 0
        for x in range(width):
            r, g, b = 30, 58, 138 # Deep Blue background

            # Simple red 'M' shape for MotoCare
            if (150 < x < 180 and 100 < y < 400) or \
               (180 <= x < 250 and y > 100 + (x-180)*0.8 and y < 400 - (x-180)*0.8) or \
               (250 <= x < 320 and y > 100 + (320-x)*0.8 and y < 400 - (320-x)*0.8) or \
               (320 < x < 350 and 100 < y < 400):
                r, g, b = 239, 68, 68 # Red

            # White Gear/Motorcycle wheel outline
            center_x, center_y = width // 2, height // 2
            dist_to_center = math.sqrt((x - center_x)**2 + (y - center_y)**2)
            if 180 < dist_to_center < 200: # Ring thickness
                r, g, b = 255, 255, 255 # White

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
