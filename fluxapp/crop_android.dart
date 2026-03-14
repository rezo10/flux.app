import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final file = File('assets/images/newlogoflux.png');
  final image = img.decodeImage(file.readAsBytesSync())!;
  
  int minX = image.width;
  int minY = image.height;
  int maxX = 0;
  int maxY = 0;

  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      if (image.getPixelSafe(x, y).a > 200) { 
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }

  int w = maxX - minX + 1;
  int h = maxY - minY + 1;

  int longest = w > h ? w : h;
  
  // Add 30% padding to prevent the white lightning bolt from being too huge or cut off
  int padding = (longest * 0.3).toInt();
  int newSize = longest + padding * 2;
  
  int cropDestX = padding + (longest - w) ~/ 2;
  int cropDestY = padding + (longest - h) ~/ 2;

  final finalImg = img.Image(width: newSize, height: newSize); 
  
  // Fill the whole background with the exact edge color of the blue rounded rect
  img.fill(finalImg, color: img.ColorRgba8(31, 66, 156, 255));
  
  final croppedPixels = img.copyCrop(image, x: minX, y: minY, width: w, height: h);
  
  // Also blend it properly so anti-aliasing doesn't show black
  img.compositeImage(finalImg, croppedPixels, dstX: cropDestX, dstY: cropDestY);

  File('assets/images/android_icon.png').writeAsBytesSync(img.encodePng(finalImg));
  print('Saved as android_icon.png (size: ${newSize}x${newSize}) with safe padding for adaptive icon.');
}
