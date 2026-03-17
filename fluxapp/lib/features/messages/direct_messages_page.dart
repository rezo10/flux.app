import 'package:flutter/material.dart';

import '../../theme.dart';

/// Placeholder for Direct Messages. Entry point from feed AppBar.
class DirectMessagesPage extends StatelessWidget {
  const DirectMessagesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FluxColors.background,
      appBar: AppBar(
        backgroundColor: FluxColors.background,
        elevation: 0,
        title: const Text('Mesajlar'),
        leading: const FluxPillBackButton(),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Mesajlar çok yakında...',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: FluxColors.textSecondary,
                ),
          ),
        ),
      ),
    );
  }
}
