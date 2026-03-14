import 'dart:io';
import 'package:image/image.dart' as img;

void main() async {
  final path = 'assets/images/LOGOOFFLUX.png';
  final outPath = 'assets/images/LOGOOFFLUX_transparent_cropped.png';
  
  final bytes = await File(path).readAsBytes();
  final image = img.decodeImage(bytes);
  if (image == null) return;
  
  // 1. Dışardaki siyah alanları tamamen saydam yap
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      final p = image.getPixel(x, y);
      // r,g,b = 0 or close to 0 meaning it's pure black padding
      // but only if it's the external padding. To be safe, anything almost black
      // will be made transparent. Logo is dark blue (13, 27, 46).
      if (p.r < 5 && p.g < 5 && p.b < 5) {
        image.setPixel(x, y, img.ColorRgba8(0, 0, 0, 0));
      }
    }
  }
  
  // 2. Transparan olmayan (a > 0) piksellerin sınırlarını bul
  int minX = image.width;
  int minY = image.height;
  int maxX = 0;
  int maxY = 0;
  
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      final pixel = image.getPixel(x, y);
      if (pixel.a > 10) { 
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  
  if (minX > maxX || minY > maxY) {
    print("Cannot find valid region.");
    return;
  }
  
  // 3. Sınırları kırp
  final cropped = img.copyCrop(image, x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1);
  
  // 4. PNG olarak kaydet, saydamlık korunsun
  final outBytes = img.encodePng(cropped);
  await File(outPath).writeAsBytes(outBytes);
  print('Cropped successfully to \${maxX - minX + 1}x\${maxY - minY + 1} with transparent background.');
}
