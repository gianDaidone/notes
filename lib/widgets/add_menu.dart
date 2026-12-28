import 'package:flutter/material.dart';

import '../core/theme.dart';

typedef AddAction = ({IconData icon, String label, VoidCallback onTap});

/// Il "+": apre le azioni impilate sopra di sé e diventa una "X".
class AddMenuButton extends StatelessWidget {
  const AddMenuButton({super.key, required this.actions});

  final List<AddAction> actions;

  Future<void> _open(BuildContext context) async {
    // Distanza del bottone dai bordi, per sovrapporre la "X" allo stesso punto.
    final box = context.findRenderObject()! as RenderBox;
    final corner = box.localToGlobal(box.size.bottomRight(Offset.zero));
    final screen = MediaQuery.sizeOf(context);
    final action = await Navigator.of(context).push<AddAction>(
      _AddMenuRoute(
        actions: actions,
        right: screen.width - corner.dx,
        bottom: screen.height - corner.dy,
        reduceMotion: MediaQuery.disableAnimationsOf(context),
      ),
    );
    action?.onTap();
  }

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    heroTag: null,
    tooltip: 'Aggiungi',
    elevation: 0,
    highlightElevation: 0,
    backgroundColor: context.colors.primary,
    foregroundColor: context.colors.onPrimary,
    onPressed: () => _open(context),
    child: const Icon(Icons.add_rounded, size: 28),
  );
}

class _AddMenuRoute extends PopupRoute<AddAction> {
  _AddMenuRoute({
    required this.actions,
    required this.right,
    required this.bottom,
    required this.reduceMotion,
  });

  final List<AddAction> actions;
  final double right;
  final double bottom;
  final bool reduceMotion;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.4);

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Chiudi menu';

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 280);

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final c = context.colors;
    return Stack(
      children: [
        Positioned(
          right: right,
          bottom: bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, action) in actions.indexed)
                _Appear(
                  animation: animation,
                  // La più vicina al dito compare per prima.
                  order: actions.length - 1 - i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: c.primaryContainer,
                        foregroundColor: c.onPrimaryContainer,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                      ),
                      onPressed: () => Navigator.pop(context, action),
                      icon: Icon(action.icon, size: 24),
                      label: Text(action.label),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              FloatingActionButton(
                heroTag: null,
                tooltip: 'Chiudi',
                elevation: 0,
                highlightElevation: 0,
                backgroundColor: c.primary,
                foregroundColor: c.onPrimary,
                onPressed: () => Navigator.pop(context),
                child: RotationTransition(
                  turns: Tween(begin: 0.0, end: 0.125).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
                  child: const Icon(Icons.add_rounded, size: 28),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Appear extends StatelessWidget {
  const _Appear({
    required this.animation,
    required this.order,
    required this.child,
  });

  final Animation<double> animation;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(0.15 * order, 1, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween(begin: 0.7, end: 1.0).animate(curved),
        alignment: Alignment.centerRight,
        child: child,
      ),
    );
  }
}
