import 'dart:io';

void main() {
  final dir = Directory(r'c:\Users\user\Desktop\fluxappproje\fluxapp\lib');
  int updatedFiles = 0;

  for (final entity in dir.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      final content = entity.readAsStringSync();
      
      final regex = RegExp(r"(['" + '"' + r"])user_id\1\s*:");
      if (regex.hasMatch(content)) {
        final newContent = content.replaceAll(regex, "'profile_id':");
        if (newContent != content) {
          entity.writeAsStringSync(newContent);
          print('Updated insert/update keys in: ${entity.path}');
          updatedFiles++;
        }
      }
    }
  }

  print('Total files updated: \$updatedFiles');
}
