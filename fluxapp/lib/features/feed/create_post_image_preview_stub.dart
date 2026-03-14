import 'package:flutter/material.dart';

/// Web: show image from blob URL via Image.network.
Widget buildPostImagePreview(String path) {
  return Image.network(
    path,
    fit: BoxFit.cover,
    width: double.infinity,
    height: 280,
  );
}
