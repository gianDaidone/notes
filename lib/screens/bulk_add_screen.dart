import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/bulk_parser.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_scope.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';

/// Aggiunta di più password da un testo incollato (vedi [parseBulk]).
class BulkAddScreen extends StatefulWidget {
  const BulkAddScreen({super.key, required this.folder});

  final Folder folder;

  @override
  State<BulkAddScreen> createState() => _BulkAddScreenState();
}

class _BulkAddScreenState extends State<BulkAddScreen> {
  final _text = TextEditingController();
  BulkResult _result = parseBulk('');
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() => _result = parseBulk(_text.text)));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final pasted = data?.text ?? '';
    if (pasted.trim().isEmpty) {
      showSnack(context, 'Non c\'è testo negli appunti.');
      return;
    }
    _text.text = _text.text.trim().isEmpty
        ? pasted
        : '${_text.text.trimRight()}\n\n$pasted';
  }

  Future<void> _save() async {
    final items = _result.items;
    setState(() => _saving = true);
    try {
      await AppScope.of(context).vault.addEntries(items, widget.folder.id);
      if (!mounted) return;
      showSnack(
        context,
        items.length == 1
            ? 'Password aggiunta'
            : '${items.length} password aggiunte',
      );
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, 'Password non aggiunte. Riprova.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (:items, :errors) = _result;
    final muted = context.colors.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Più password insieme'),
        actions: [
          TextButton.icon(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste_rounded, size: 20),
            label: const Text('Incolla'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(pagePadding),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    child: Text(
                      'Scrivi sito, username e password su tre righe. Lascia '
                      'una riga vuota prima della password successiva.',
                      style: context.text.bodyMedium!.copyWith(color: muted),
                    ),
                  ),
                  Segment(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: TextField(
                        controller: _text,
                        minLines: 7,
                        maxLines: 14,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        keyboardType: TextInputType.multiline,
                        style: context.text.bodyLarge,
                        decoration: InputDecoration.collapsed(
                          hintText:
                              'Google\nmario@email.com\nlaMiaPassword\n\n'
                              'Netflix\nmario@email.com\naltraPassword',
                          hintStyle: context.text.bodyLarge!.copyWith(
                            color: muted.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (errors.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const GroupTitle('Da correggere'),
                    Group(
                      children: [
                        for (final e in errors)
                          ItemRow(
                            leading: Icon(
                              Icons.error_outline_rounded,
                              color: context.colors.error,
                            ),
                            title: e.text,
                            subtitle:
                                'Riga ${e.line}: servono 3 righe, qui '
                                '${e.lineCount == 1 ? 'ce n\'è 1' : 'ce ne sono ${e.lineCount}'}.',
                            subtitleLines: 2,
                          ),
                      ],
                    ),
                  ],
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const GroupTitle('Riconosciute'),
                    Group(
                      children: [
                        for (final item in items)
                          ItemRow(
                            leading: Mark.password(item.siteName),
                            title: item.siteName,
                            subtitle: item.username,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(pagePadding),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving || items.isEmpty || errors.isNotEmpty
                      ? null
                      : _save,
                  child: Text(
                    items.isEmpty
                        ? 'Aggiungi password'
                        : 'Aggiungi ${items.length} password',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
