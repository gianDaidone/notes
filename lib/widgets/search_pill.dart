import 'package:flutter/material.dart';

import '../core/theme.dart';

class SearchPill extends StatelessWidget {
  const SearchPill({
    super.key,
    required this.controller,
    required this.hint,
    this.trailing,
  });

  final TextEditingController controller;
  final String hint;

  /// Mostrato quando il campo è vuoto.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;
    return Material(
      color: context.colors.surfaceBright,
      shape: const StadiumBorder(),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            const SizedBox(width: 16),
            Icon(Icons.search_rounded, color: muted),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                textInputAction: TextInputAction.search,
                style: context.text.bodyLarge,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: hint,
                  hintStyle: context.text.bodyLarge!.copyWith(color: muted),
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? trailing ?? const SizedBox.shrink()
                  : IconButton(
                      tooltip: 'Cancella ricerca',
                      onPressed: controller.clear,
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
