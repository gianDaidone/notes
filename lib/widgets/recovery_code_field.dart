import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'group.dart';

class RecoveryCodeField extends StatelessWidget {
  const RecoveryCodeField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Segment(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
      child: TextField(
        controller: controller,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        textCapitalization: TextCapitalization.characters,
        minLines: 1,
        maxLines: 2,
        keyboardType: TextInputType.text,
        style: context.text.bodyLarge,
        decoration: const InputDecoration(
          border: InputBorder.none,
          labelText: 'Codice di recupero',
        ),
      ),
    ),
  );
}
