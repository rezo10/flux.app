import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final image = img.decodeImage(File('assets/images/newlogoflux.png').readAsBytesSync())!;
  print('Size: ${image.width}x${image.height}');
  
  for(int y=image.height~/4; y<image.height~/2; y+=50) {
     final p1 = image.getPixelSafe(image.width~/4, y);
     final hex = p1.r.toInt().toRadixString(16).padLeft(2, '0') + 
                 p1.g.toInt().toRadixString(16).padLeft(2, '0') + 
                 p1.b.toInt().toRadixString(16).padLeft(2, '0');
     print('Hex color at (width/4, $y): #$hex (alpha: ${p1.a})');
  }
}
