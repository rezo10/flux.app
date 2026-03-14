import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final file = File('assets/images/newlogoflux.png');
  final image = img.decodeImage(file.readAsBytesSync())!;
  
  int minX = image.width;
  int minY = image.height;
  int maxX = 0;
  int maxY = 0;

  // Scan with an alpha threshold of 40 (approx 15% opacity) to ignore faint bottom shadows/glows
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      final pixel = image.getPixel(x, y);
      if (pixel.a > 40) { 
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }

  print('Original size: \${image.width}x\${image.height}');
  print('Non-transparent bounds (threshold 40): minX=\$minX minY=\$minY maxX=\$maxX maxY=\$maxY');

  int w = maxX - minX + 1;
  int h = maxY - minY + 1;
  print('Cropped area size: \${w}x\${h}');

  int longest = w > h ? w : h;
  int padding = (longest * 0.1).toInt();
  int newSize = longest + padding * 2;
  
  // Calculate center offsets for cropped rect inside the new square
  int cropDestX = padding + (longest - w) ~/ 2;
  int cropDestY = padding + (longest - h) ~/ 2;

  final finalImg = img.Image(width: newSize, height: newSize); // full transparent
  
  // Copy the cropped opaque region
  final croppedPixels = img.copyCrop(image, x: minX, y: minY, width: w, height: h);
  
  img.compositeImage(finalImg, croppedPixels, dstX: cropDestX, dstY: cropDestY);

  File('assets/images/trimmed_logo.png').writeAsBytesSync(img.encodePng(finalImg));
  print('Trimmed and padded logo saved as trimmed_logo.png (size: \${newSize}x\${newSize})');
}
