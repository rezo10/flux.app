import 'dart:io';
import 'package:image/image.dart' as img;

void main() async {
  final imagePath = 'assets/images/LOGOOFFLUX.png';
  final outputPath = 'assets/images/LOGOOFFLUX_icon.png';
  
  // Read the image
  final bytes = await File(imagePath).readAsBytes();
  final image = img.decodeImage(bytes);
  if (image == null) return;
  
  // Create a new solid background image matching the dimension
  // Ensure the final image is a perfect square
  final size = image.width > image.height ? image.width : image.height;
  final squareBg = img.Image(width: size, height: size);
  
  // adaptive_icon_background is #1B2B45 i.e., rgb(27, 43, 69)
  final bgColor = img.ColorRgb8(27, 43, 69); // #1B2B45
  
  // Fill the square with bgColor
  for (int y = 0; y < squareBg.height; y++) {
    for (int x = 0; x < squareBg.width; x++) {
      squareBg.setPixel(x, y, bgColor);
    }
  }
  
  // Find bounding box to crop the original image to only opaque pixels
  int minX = image.width;
  int minY = image.height;
  int maxX = 0;
  int maxY = 0;
  
  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      final pixel = image.getPixel(x, y);
      if (pixel.a > 0) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  
  final cropped = img.copyCrop(image, x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1);
  final offsetX = (size - cropped.width) ~/ 2;
  final offsetY = (size - cropped.height) ~/ 2;
  
  // composite the cropped image onto the solid square background
  img.compositeImage(squareBg, cropped, dstX: offsetX, dstY: offsetY);

  final outBytes = img.encodePng(squareBg);
  await File(outputPath).writeAsBytes(outBytes);
  print('Success! Created app icon at $outputPath');
}
