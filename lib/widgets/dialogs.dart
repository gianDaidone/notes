import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/models.dart';
import 'group.dart';

void showSnack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Restituisce true se l'utente conferma un'azione che fa perdere dati.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Elimina',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.colors.error),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Chiede il nome di una cartella nuova o esistente; null se annullato.
Future<String?> askFolderName(BuildContext context, {String? current}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _FolderNameDialog(current: current),
    );

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog({this.current});

  final String? current;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.current == null ? 'Nuova cartella' : 'Rinomina'),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _save(),
      decoration: const InputDecoration(labelText: 'Nome', filled: true),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) => TextButton(
          onPressed: value.text.trim().isEmpty ? null : _save,
          child: Text(widget.current == null ? 'Crea' : 'Salva'),
        ),
      ),
    ],
  );
}

/// Destinazione scelta; [id] null = Home.
typedef FolderChoice = ({String? id});

Future<FolderChoice?> pickFolder(
  BuildContext context, {
  required String title,
  required List<Folder> folders,
  bool allowHome = false,
  FolderChoice? selected,
}) => showModalBottomSheet<FolderChoice>(
  context: context,
  isScrollControlled: true,
  constraints: BoxConstraints(
    maxHeight: MediaQuery.sizeOf(context).height * 0.7,
  ),
  builder: (context) {
    final options = <({FolderChoice choice, String name, IconData icon})>[
      if (allowHome)
        (choice: (id: null), name: 'Home', icon: Icons.home_rounded),
      for (final f in folders)
        (choice: (id: f.id), name: f.name, icon: Icons.folder_rounded),
    ];
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text(title, style: context.text.titleLarge),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                pagePadding,
                0,
                pagePadding,
                pagePadding,
              ),
              itemCount: options.length,
              itemBuilder: (context, i) {
                final option = options[i];
                final active = option.choice == selected;
                return Segment(
                  isFirst: i == 0,
                  isLast: i == options.length - 1,
                  color: active ? context.colors.primaryContainer : null,
                  onTap: () => Navigator.pop(context, option.choice),
                  child: ListTile(
                    selected: active,
                    selectedColor: context.colors.onPrimaryContainer,
                    leading: Icon(option.icon),
                    title: Text(option.name),
                    trailing: active ? const Icon(Icons.check_rounded) : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  },
);
