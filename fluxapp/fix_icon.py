from PIL import Image
import numpy as np

img_path = r'c:\Users\user\Desktop\fluxappproje\fluxapp\assets\images\LOGOOFFLUX.png'
img = Image.open(img_path).convert('RGBA')
arr = np.array(img)

# Find bounding box
alpha = arr[:, :, 3]
non_empty = alpha > 0
nonzero_rows = np.any(non_empty, axis=1)
nonzero_cols = np.any(non_empty, axis=0)
if not np.any(nonzero_rows):
    print('Empty image')
    exit(0)

rmin, rmax = np.where(nonzero_rows)[0][[0, -1]]
cmin, cmax = np.where(nonzero_cols)[0][[0, -1]]

print(f'Original size: {img.size}')
print(f'Bounding box: row {rmin}-{rmax}, col {cmin}-{cmax}')

# Now extract the cropped area
cropped = arr[rmin:rmax+1, cmin:cmax+1]
cropped_img = Image.fromarray(cropped, 'RGBA')

# To avoid rounded corners problem, we should fill transparent pixels with the most common background color
# or the background color of the top-center edge
bg_color = cropped[0, cropped.shape[1]//2] 
print(f'Detected background color from top edge center: {bg_color}')

if bg_color[3] == 0:
    # If the edge is also transparent, try some middle top point just below the transparency.
    # Actually, we can figure out the primary background color.
    from collections import Counter
    pixels = cropped.reshape(-1, 4)
    # Filter out transparent or fully white pixels (assume white is foreground)
    opaque_pixels = [tuple(p) for p in pixels if p[3] > 250 and not (p[0]>240 and p[1]>240 and p[2]>240)]
    if opaque_pixels:
        bg_color = Counter(opaque_pixels).most_common(1)[0][0]
    else:
        bg_color = (13, 27, 46, 255) # default #0D1B2E
    print(f'Detected dominant background color: {bg_color}')

# We need to fill all transparent pixels with background color
filled = np.copy(cropped)
# Where alpha is < 255 we will blend with bg_color. But simpler: just paste onto a solid background
solid_bg = Image.new('RGB', cropped_img.size, (bg_color[0], bg_color[1], bg_color[2]))
solid_bg.paste(cropped_img, (0, 0), cropped_img)
solid_bg.save(r'c:\Users\user\Desktop\fluxappproje\fluxapp\assets\images\LOGOOFFLUX_icon.png')

print("Created solid background icon at LOGOOFFLUX_icon.png!")
