import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final inputDir = Directory(r'c:\Users\user\Desktop\fluxappproje\fluxapp\screenshotsios');
  final outDir6_5 = Directory(r'c:\Users\user\Desktop\fluxappproje\fluxapp\screenshotsios\6_5_inch');
  final outDir5_5 = Directory(r'c:\Users\user\Desktop\fluxappproje\fluxapp\screenshotsios\5_5_inch');

  if (!outDir6_5.existsSync()) outDir6_5.createSync();
  if (!outDir5_5.existsSync()) outDir5_5.createSync();

  for (var entity in inputDir.listSync()) {
    if (entity is File && entity.path.toLowerCase().endsWith('.png')) {
      final bytes = entity.readAsBytesSync();
      final image = img.decodeImage(bytes);
      
      if (image != null) {
        // Resize 6.5 inch (1284 x 2778)
        final img6_5 = img.copyResize(image, width: 1284, height: 2778);
        File('${outDir6_5.path}\\${entity.uri.pathSegments.last}').writeAsBytesSync(img.encodePng(img6_5));
        
        // Resize 5.5 inch (1242 x 2208)
        final img5_5 = img.copyResize(image, width: 1242, height: 2208);
        File('${outDir5_5.path}\\${entity.uri.pathSegments.last}').writeAsBytesSync(img.encodePng(img5_5));
        
        print('Resized ${entity.uri.pathSegments.last} successfully!');
      }
    }
  }
}
