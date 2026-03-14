import 'dart:io';
import 'package:image/image.dart' as img;

void main() async {
  final file = File('../../assets/images/LOGO.png');
  final bytes = await file.readAsBytes();
  final image = img.decodeImage(bytes);
  if (image == null) return;
  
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
  
  final width = maxX - minX + 1;
  final height = maxY - minY + 1;
  final cropped = img.copyCrop(image, x: minX, y: minY, width: width, height: height);
  final croppedBytes = img.encodePng(cropped);
  await File('../../assets/images/LOGO_icon.png').writeAsBytes(croppedBytes);
  print('Cropped to $width x $height');
}
