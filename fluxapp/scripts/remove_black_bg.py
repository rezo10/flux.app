#!/usr/bin/env python3
"""Volvo logosundan siyah kenarları/çerçeveleri kaldırır. Sadece beyaz yuvarlak ve Volvo yazısı kalır."""

from PIL import Image
import os
import sys
import math

# Script'in bulunduğu dizin -> proje kökü
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)

# Giriş/çıkış dosyaları
INPUT_PATH = os.path.join(PROJECT_ROOT, "assets", "logo", "volvo_logo.png")
OUTPUT_PATH = os.path.join(PROJECT_ROOT, "assets", "logo", "volvo_logo_clean.png")


def remove_black_edges_only(img: Image.Image, threshold: int = 120, inner: float = 0.35, outer: float = 1.0) -> Image.Image:
    """
    Beyaz dairenin dışındaki siyah halkaları (çerçeveleri) şeffaf yapar.
    Ortadaki beyaz daire ve siyah VOLVO yazısı korunur.
    inner: Bu yarıçapın içi korunur (0.35 = merkezin %35'i)
    outer: Bu yarıçaptan dışı da şeffaf (1.0 = tüm görüntü)
    Aradaki siyah halka bölgesindeki koyu pikseller şeffaf yapılır.
    """
    img = img.convert("RGBA")
    w, h = img.size
    cx, cy = w / 2, h / 2
    max_r = math.sqrt(cx * cx + cy * cy)
    
    data = img.getdata()
    new_data = []
    
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            r, g, b, a = data[idx]
            brightness = (r + g + b) / 3
            
            # Merkeze normalize mesafe (0 = merkez, 1 = köşe)
            dist = math.sqrt((x - cx) ** 2 + (y - cy) ** 2) / max_r
            
            # Siyah halka bölgesi: inner ile outer arası (beyaz dairenin dışı)
            is_ring_zone = inner < dist < outer
            is_dark = brightness < threshold
            
            if is_ring_zone and is_dark:
                new_data.append((r, g, b, 0))
            else:
                new_data.append((r, g, b, a))
    
    img.putdata(new_data)
    return img


def main():
    if len(sys.argv) > 1:
        input_path = sys.argv[1]
    else:
        input_path = INPUT_PATH
    
    if not os.path.exists(input_path):
        print(f"Hata: Dosya bulunamadı: {input_path}")
        print("Kullanım: python scripts/remove_black_bg.py [giris_dosyasi.png]")
        print("Veya Volvo logosunu assets/logo/volvo_logo.png olarak koyun.")
        sys.exit(1)
    
    output_path = sys.argv[2] if len(sys.argv) > 2 else OUTPUT_PATH
    
    img = Image.open(input_path)
    result = remove_black_edges_only(img, threshold=120, inner=0.32, outer=1.0)
    
    # PNG olarak kaydet (şeffaflık destekler)
    result.save(output_path, "PNG")
    print(f"Tamamlandı: {output_path}")
    print("İnce ayar: threshold, inner (0.25-0.4), outer değerlerini scriptte değiştirin.")


if __name__ == "__main__":
    main()
