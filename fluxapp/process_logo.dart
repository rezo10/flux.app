import 'dart:io';
import 'package:image/image.dart' as img;

void main() async {
  final file = File('assets/images/fluxlogo.jpg');
  if (!file.existsSync()) {
    print('File not found');
    return;
  }
  
  final bytes = file.readAsBytesSync();
  final image = img.decodeImage(bytes);
  if (image == null) {
    print('Failed to decode');
    return;
  }
  
  // Convert image to a format that supports alpha channel if not already
  final outImage = img.Image.from(image);
  
  int minX = image.width;
  int minY = image.height;
  int maxX = 0;
  int maxY = 0;

  for (int y = 0; y < image.height; y++) {
    for (int x = 0; x < image.width; x++) {
      final p = image.getPixel(x, y);
      num r = p.r;
      num g = p.g;
      num b = p.b;
      
      // threshold for darkest black backgrounds
      if (r < 25 && g < 25 && b < 25) {
        outImage.setPixelRgba(x, y, r, g, b, 0); // make transparent
      } else {
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }
  
  if (minX <= maxX && minY <= maxY) {
      // Create cropped image
      final cropped = img.copyCrop(outImage, 
        x: minX, 
        y: minY, 
        width: maxX - minX + 1, 
        height: maxY - minY + 1);
      
      File('assets/images/fluxlogo_transparent.png').writeAsBytesSync(img.encodePng(cropped));
      print('Processed successfully');
  } else {
      File('assets/images/fluxlogo_transparent.png').writeAsBytesSync(img.encodePng(outImage));
      print('Processed with no crop');
  }
}
