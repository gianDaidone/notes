import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../core/theme.dart';

/// Aspetto del testo nelle note e nelle note delle password.
DefaultStyles noteStyles(BuildContext context) {
  final body = context.text.bodyLarge!.copyWith(height: 1.5);
  DefaultTextBlockStyle block(TextStyle style, double top, double bottom) =>
      DefaultTextBlockStyle(
        style,
        HorizontalSpacing.zero,
        VerticalSpacing(top, bottom),
        VerticalSpacing.zero,
        null,
      );
  return DefaultStyles(
    paragraph: block(body, 0, 4),
    placeHolder: block(body.copyWith(color: context.colors.outline), 0, 4),
    h2: block(context.text.titleLarge!.copyWith(height: 1.3), 12, 4),
    leading: block(body, 0, 0),
    lists: DefaultListBlockStyle(
      body,
      HorizontalSpacing.zero,
      const VerticalSpacing(2, 2),
      const VerticalSpacing(0, 2),
      null,
      null,
    ),
  );
}

/// Formattazione essenziale, sempre sopra la tastiera.
class FormatBar extends StatelessWidget {
  const FormatBar({super.key, required this.controller, this.withTitle = true});

  final QuillController controller;
  final bool withTitle;

  static const _actions = <(IconData, String, Attribute<dynamic>)>[
    (Icons.format_bold_rounded, 'Grassetto', Attribute.bold),
    (Icons.format_italic_rounded, 'Corsivo', Attribute.italic),
    (Icons.format_underlined_rounded, 'Sottolineato', Attribute.underline),
    (Icons.strikethrough_s_rounded, 'Barrato', Attribute.strikeThrough),
    (Icons.title_rounded, 'Titolo', Attribute.h2),
    (Icons.format_list_bulleted_rounded, 'Elenco puntato', Attribute.ul),
    (Icons.format_list_numbered_rounded, 'Elenco numerato', Attribute.ol),
    (Icons.checklist_rounded, 'Lista di controllo', Attribute.unchecked),
  ];

  bool _isOn(Map<String, Attribute<dynamic>> current, Attribute<dynamic> a) {
    final value = current[a.key]?.value;
    // Una voce spuntata fa comunque parte di una lista di controllo.
    return value == a.value ||
        (a == Attribute.unchecked && value == Attribute.checked.value);
  }

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: Material(
      color: context.colors.surface,
      borderRadius: const BorderRadius.vertical(top: groupRadius),
      child: Container(
        height: 64 + MediaQuery.paddingOf(context).bottom,
        padding: MediaQuery.paddingOf(context).copyWith(top: 0),
        width: double.infinity,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final current = controller.getSelectionStyle().attributes;
            return ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final (icon, label, attribute) in _actions)
                  if (withTitle || attribute != Attribute.h2)
                    _button(context, icon, label, attribute, current),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _button(
    BuildContext context,
    IconData icon,
    String label,
    Attribute<dynamic> attribute,
    Map<String, Attribute<dynamic>> current,
  ) {
    final on = _isOn(current, attribute);
    return IconButton(
      tooltip: label,
      isSelected: on,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        foregroundColor: on
            ? context.colors.onPrimaryContainer
            : context.colors.onSurfaceVariant,
        backgroundColor: on ? context.colors.primaryContainer : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(on ? 16 : 24),
        ),
      ),
      onPressed: () => controller.formatSelection(
        on ? Attribute.clone(attribute, null) : attribute,
      ),
      icon: Icon(icon),
    );
  }
}
