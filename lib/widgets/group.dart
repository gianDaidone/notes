import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Riga di un gruppo: gli angoli sono ampi solo ai bordi del gruppo.
class Segment extends StatelessWidget {
  const Segment({
    super.key,
    this.isFirst = true,
    this.isLast = true,
    this.color,
    this.onTap,
    this.onLongPress,
    required this.child,
  });

  final bool isFirst;
  final bool isLast;
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: isLast ? 0 : 2),
    child: Material(
      color: color ?? context.colors.surfaceBright,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(
        top: isFirst ? groupRadius : segmentRadius,
        bottom: isLast ? groupRadius : segmentRadius,
      ),
      child: InkWell(onTap: onTap, onLongPress: onLongPress, child: child),
    ),
  );
}

/// Contenuto di un gruppo corto, tutto costruito subito.
class Group extends StatelessWidget {
  const Group({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed)
        Segment(
          isFirst: i == 0,
          isLast: i == children.length - 1,
          child: child,
        ),
    ],
  );
}

/// Titolo e gruppo di righe dentro una lista a scorrimento.
class SliverGroup extends StatelessWidget {
  const SliverGroup({
    super.key,
    this.title,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String? title;
  final int itemCount;
  final Widget Function(BuildContext context, int i, bool first, bool last)
  itemBuilder;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: pagePadding),
    sliver: SliverMainAxisGroup(
      slivers: [
        if (title != null) SliverToBoxAdapter(child: GroupTitle(title!)),
        SliverList.builder(
          itemCount: itemCount,
          itemBuilder: (context, i) =>
              itemBuilder(context, i, i == 0, i == itemCount - 1),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    ),
  );
}

class GroupTitle extends StatelessWidget {
  const GroupTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: context.text.titleSmall!.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

/// Riga con un segno a sinistra, un titolo e un testo secondario.
class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.subtitleLines = 1,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final int subtitleLines;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 72),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleMedium,
                ),
                if (subtitle?.isNotEmpty ?? false)
                  Text(
                    subtitle!,
                    maxLines: subtitleLines,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// Segno a sinistra di una riga: tondo per le password, squadrato per le altre.
class Mark extends StatelessWidget {
  const Mark.folder({super.key})
    : _icon = Icons.folder_rounded,
      _letter = null,
      _isNote = false;

  const Mark.note({super.key})
    : _icon = Icons.notes_rounded,
      _letter = null,
      _isNote = true;

  const Mark.password(String this._letter, {super.key})
    : _icon = null,
      _isNote = false;

  final IconData? _icon;
  final String? _letter;
  final bool _isNote;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final foreground = _isNote ? c.onTertiaryContainer : c.onPrimaryContainer;
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _isNote ? c.tertiaryContainer : c.primaryContainer,
          borderRadius: BorderRadius.circular(_letter == null ? 12 : 20),
        ),
        child: _letter == null
            ? Icon(_icon, size: 22, color: foreground)
            : Text(
                _letter.trim().characters.firstOrNull?.toUpperCase() ?? '',
                style: context.text.titleMedium!.copyWith(color: foreground),
              ),
      ),
    );
  }
}
