import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final inputPath = r'c:\Users\user\Desktop\fluxappproje\fluxapp\assets\images\flux_icon_aggressive.png';
  final outputPath = r'c:\Users\user\Desktop\fluxappproje\fluxapp\assets\images\flux_icon_aggressive.png';

  final bytes = File(inputPath).readAsBytesSync();
  final original = img.decodeImage(bytes)!;

  final size = 1024;
  
  // Scale up by 12% so the rounded corners go beyond the canvas edges
  // This ensures no background shows through at corners
  final scaleFactor = 1.12;
  final scaledSize = (size * scaleFactor).round();

  // Scale up the original icon
  final scaled = img.copyResize(
    original,
    width: scaledSize,
    height: scaledSize,
    interpolation: img.Interpolation.cubic,
  );

  // Get the background blue color from the center of the image  
  final bgColor = original.getPixel(size ~/ 2, 10); // top center, should be bg
  
  // Create output canvas filled with the background blue
  final result = img.Image(width: size, height: size);
  img.fill(result, color: bgColor);

  // Center-crop the scaled image onto the canvas
  // (The edges/corners of the scaled image will be outside canvas = clipped)
  final offsetX = (scaledSize - size) ~/ 2;
  final offsetY = (scaledSize - size) ~/ 2;

  img.compositeImage(
    result,
    scaled,
    dstX: 0,
    dstY: 0,
    dstW: size,
    dstH: size,
    srcX: offsetX,
    srcY: offsetY,
    srcW: size,
    srcH: size,
  );

  File(outputPath).writeAsBytesSync(img.encodePng(result));
  print('Done! Icon expanded and saved. Corners now fill to edges.');
}
