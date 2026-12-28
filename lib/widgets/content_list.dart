import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/models.dart';
import 'group.dart';

/// Gruppo di password. [folderName] è mostrato solo nei risultati di ricerca.
class PasswordGroup extends StatelessWidget {
  const PasswordGroup({
    super.key,
    required this.entries,
    required this.onTap,
    this.folderName,
  });

  final List<Entry> entries;
  final ValueChanged<Entry> onTap;
  final String? Function(String? folderId)? folderName;

  @override
  Widget build(BuildContext context) => SliverGroup(
    title: 'Password',
    itemCount: entries.length,
    itemBuilder: (context, i, first, last) {
      final entry = entries[i];
      return Segment(
        isFirst: first,
        isLast: last,
        onTap: () => onTap(entry),
        child: ItemRow(
          leading: Mark.password(entry.siteName),
          title: entry.siteName,
          subtitle: entry.username,
          trailing: FolderLabel(folderName?.call(entry.folderId)),
        ),
      );
    },
  );
}

class NoteGroup extends StatelessWidget {
  const NoteGroup({
    super.key,
    required this.notes,
    required this.onTap,
    this.folderName,
  });

  final List<Note> notes;
  final ValueChanged<Note> onTap;
  final String? Function(String? folderId)? folderName;

  @override
  Widget build(BuildContext context) => SliverGroup(
    title: 'Note',
    itemCount: notes.length,
    itemBuilder: (context, i, first, last) {
      final note = notes[i];
      return Segment(
        isFirst: first,
        isLast: last,
        onTap: () => onTap(note),
        child: ItemRow(
          leading: const Mark.note(),
          title: note.displayTitle,
          subtitle: note.preview,
          subtitleLines: 2,
          trailing: FolderLabel(folderName?.call(note.folderId)),
        ),
      );
    },
  );
}

class FolderLabel extends StatelessWidget {
  const FolderLabel(this.name, {super.key});

  final String? name;

  @override
  Widget build(BuildContext context) => name == null
      ? const SizedBox.shrink()
      : Container(
          constraints: const BoxConstraints(maxWidth: 110),
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            name!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        );
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(40, 24, 40, 120),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.text.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.text.bodyLarge!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}
