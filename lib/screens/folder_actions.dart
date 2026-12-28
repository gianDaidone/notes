import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_scope.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';

/// Azioni aperte tenendo premuta una cartella nella Home.
Future<void> showFolderActions(BuildContext context, Folder folder) async {
  final action = await showModalBottomSheet<_Action>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              child: Text(folder.name, style: context.text.titleLarge),
            ),
            Group(
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Rinomina'),
                  onTap: () => Navigator.pop(context, _Action.rename),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Elimina'),
                  textColor: context.colors.error,
                  iconColor: context.colors.error,
                  onTap: () => Navigator.pop(context, _Action.delete),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case _Action.rename:
      await renameFolder(context, folder);
    case _Action.delete:
      await deleteFolder(context, folder);
    case null:
  }
}

enum _Action { rename, delete }

Future<void> renameFolder(BuildContext context, Folder folder) async {
  final vault = AppScope.of(context).vault;
  final name = await askFolderName(context, current: folder.name);
  if (name != null) await vault.renameFolder(folder.id, name);
}

/// Elimina la cartella chiedendo cosa fare del contenuto. True se eliminata.
Future<bool> deleteFolder(BuildContext context, Folder folder) async {
  final vault = AppScope.of(context).vault;
  if (folder.isEmpty) {
    final confirmed = await confirmDelete(
      context,
      title: 'Eliminare "${folder.name}"?',
      message: 'La cartella è vuota.',
    );
    if (confirmed) await vault.deleteFolder(folder.id);
    return confirmed;
  }

  final others = (await vault.folders())
      .where((f) => f.id != folder.id)
      .toList();
  if (!context.mounted) return false;
  // Nella Home possono stare solo le note.
  final allowHome = folder.passwordCount == 0;
  final canMove = others.isNotEmpty || allowHome;

  final choice = await showDialog<_Content>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Eliminare "${folder.name}"?'),
      content: Text(
        'Contiene ${folder.summary}. '
        '${canMove ? 'Puoi spostare tutto altrove prima di eliminarla.' : 'Per conservare il contenuto, crea prima un\'altra cartella in cui '
                  'spostarlo.'}',
      ),
      actionsOverflowDirection: VerticalDirection.down,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annulla'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: context.colors.error),
          onPressed: () => Navigator.pop(context, _Content.delete),
          child: const Text('Elimina tutto'),
        ),
        if (canMove)
          TextButton(
            onPressed: () => Navigator.pop(context, _Content.move),
            child: const Text('Sposta contenuto'),
          ),
      ],
    ),
  );
  if (choice == null) return false;
  if (choice == _Content.delete) {
    await vault.deleteFolder(folder.id);
    return true;
  }
  if (!context.mounted) return false;
  final target = await pickFolder(
    context,
    title: 'Sposta contenuto in',
    folders: others,
    allowHome: allowHome,
  );
  if (target == null) return false;
  await vault.deleteFolderMovingContent(folder.id, target.id);
  return true;
}

enum _Content { move, delete }
