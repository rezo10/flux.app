import 'dart:io';

import 'package:flutter/material.dart';

/// Mobile/Desktop: show image from file path via Image.file.
Widget buildPostImagePreview(String path) {
  return Image.file(
    File(path),
    fit: BoxFit.cover,
    width: double.infinity,
    height: 280,
  );
}
