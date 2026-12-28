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
  List<Credentials> _items = const [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() => _items = parseBulk(_text.text)));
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
    final items = _items;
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

  /// Mostra come è stata letta la voce, così un errore si nota subito.
  String _summary(Credentials item) => [
    [
      if (item.username.isEmpty) 'Senza username' else item.username,
      if (item.password.isEmpty) 'senza password',
    ].join(', '),
    if (item.note case final note?) 'Nota: ${note.text.replaceAll('\n', ' ')}',
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final items = _items;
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
                      'Per ogni password scrivi, una riga ciascuno: sito, '
                      'username e password. Se un dato manca, lascia la sua '
                      'riga vuota. Sotto puoi aggiungere una nota, anche su '
                      'più righe. Poi lascia una riga vuota e passa alla '
                      'password successiva.',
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
                              'Google\nmario@email.com\nlaMiaPassword\n'
                              'Account di lavoro\n\n'
                              'Netflix\nmario@email.com\naltraPassword',
                          hintStyle: context.text.bodyLarge!.copyWith(
                            color: muted.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const GroupTitle('Riconosciute'),
                    Group(
                      children: [
                        for (final item in items)
                          ItemRow(
                            leading: Mark.password(item.siteName),
                            title: item.siteName,
                            subtitle: _summary(item),
                            subtitleLines: 2,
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
                  onPressed: _saving || items.isEmpty ? null : _save,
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
