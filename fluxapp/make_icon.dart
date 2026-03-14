import 'dart:io';
import 'package:image/image.dart' as img;

void main() async {
  final imagePath = 'assets/images/LOGOOFFLUX.png';
  final outputPath = 'assets/images/LOGOOFFLUX_appicon.png';
  
  final bytes = await File(imagePath).readAsBytes();
  final image = img.decodeImage(bytes);
  if (image == null) {
    print('Failed to decode image');
    return;
  }
  
  // Find the edge color at the top center to use as the background fill
  img.Color? bgColor;
  for (int y = 0; y < image.height; y++) {
    final p = image.getPixelSafe(image.width ~/ 2, y);
    if (p.a == 255) {
      bgColor = p;
      break;
    }
  }
  
  // Fallback to a dark blue color if we couldn't find an opaque pixel
  if (bgColor == null) {
    bgColor = img.ColorRgb8(13, 27, 46);
  }
  
  final squareBg = img.Image(width: image.width, height: image.height);
  
  // Fill the square with bgColor
  for (int y = 0; y < squareBg.height; y++) {
    for (int x = 0; x < squareBg.width; x++) {
      squareBg.setPixel(x, y, bgColor);
    }
  }
  
  // Composite the original image onto the solid square background
  // No resizing, no cropping. Exactly the same size so it fills the screen perfectly.
  img.compositeImage(squareBg, image, dstX: 0, dstY: 0);

  final outBytes = img.encodePng(squareBg);
  await File(outputPath).writeAsBytes(outBytes);
  print('Success! Created app icon at $outputPath');
}
