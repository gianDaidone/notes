import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../core/constants.dart';
import '../core/crypto.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../data/vault_repository.dart';
import '../state/app_scope.dart';
import '../widgets/dialogs.dart';

/// Editor di una nota. Salva da solo: mentre si scrive, quando l'app passa in
/// background (prima del blocco automatico) e all'uscita.
class NoteScreen extends StatefulWidget {
  const NoteScreen({super.key, this.note, this.folderId});

  /// Null per una nota nuova, creata in [folderId] (null = Home).
  final Note? note;
  final String? folderId;

  @override
  State<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends State<NoteScreen> with WidgetsBindingObserver {
  late final VaultRepository _vault;
  late final String _id = widget.note?.id ?? generateId();
  late final int _createdAt =
      widget.note?.createdAt ?? DateTime.now().millisecondsSinceEpoch;
  late String? _folderId = widget.note?.folderId ?? widget.folderId;
  late final _title = TextEditingController(text: widget.note?.title);
  late final _editor = QuillController(
    document: switch (widget.note?.delta) {
      final delta? => Document.fromJson(delta),
      null => Document(),
    },
    selection: const TextSelection.collapsed(offset: 0),
  );
  final _editorFocus = FocusNode();
  final _editorScroll = ScrollController();
  late final StreamSubscription<DocChange> _changes;
  late String _savedTitle = _title.text;
  late bool _isStored = widget.note != null;
  Timer? _autosave;
  bool _dirty = false;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    // Serve anche in dispose(), dove il contesto non è più utilizzabile.
    _vault = AppScope.of(context).vault;
    WidgetsBinding.instance.addObserver(this);
    _title.addListener(() {
      if (_title.text != _savedTitle) _onChanged();
    });
    _changes = _editor.document.changes.listen((_) => _onChanged());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    _changes.cancel();
    _title.dispose();
    _editor.dispose();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save();
  }

  void _onChanged() {
    _dirty = true;
    _autosave?.cancel();
    _autosave = Timer(noteAutosaveDelay, _save);
  }

  Future<void> _save() async {
    _autosave?.cancel();
    // Dopo il blocco la chiave non c'è più, ma la nota è già stata salvata.
    if (!_dirty || _deleted || _vault.masterKey() == null) return;
    final note = Note(
      id: _id,
      title: _title.text.trim(),
      text: _editor.document.toPlainText().trim(),
      delta: _editor.document.toDelta().toJson(),
      folderId: _folderId,
      createdAt: _createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    // Una nota nuova rimasta vuota non viene creata.
    if (note.isEmpty && !_isStored) return;
    _dirty = false;
    _isStored = true;
    _savedTitle = _title.text;
    try {
      await _vault.saveNote(note);
    } catch (_) {
      _dirty = true;
      if (mounted) showSnack(context, 'Nota non salvata. Riprova.');
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Eliminare la nota?',
      message: 'Il contenuto non si potrà recuperare.',
    );
    if (!confirmed || !mounted) return;
    _deleted = true;
    _autosave?.cancel();
    if (_isStored) await _vault.deleteNote(_id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _move() async {
    final folders = await _vault.folders();
    if (!mounted) return;
    final choice = await pickFolder(
      context,
      title: 'Sposta nota in',
      folders: folders,
      allowHome: true,
      selected: (id: _folderId),
    );
    if (choice == null || choice.id == _folderId || !mounted) return;
    _folderId = choice.id;
    _dirty = true;
    await _save();
    if (!mounted) return;
    final name = folders.where((f) => f.id == choice.id).firstOrNull?.name;
    showSnack(context, 'Nota spostata in ${name ?? 'Home'}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceBright,
    appBar: AppBar(
      backgroundColor: context.colors.surfaceBright,
      actions: [
        ListenableBuilder(
          listenable: _editor,
          builder: (context, _) => Row(
            children: [
              IconButton(
                tooltip: 'Annulla',
                onPressed: _editor.hasUndo ? _editor.undo : null,
                icon: const Icon(Icons.undo_rounded),
              ),
              IconButton(
                tooltip: 'Ripeti',
                onPressed: _editor.hasRedo ? _editor.redo : null,
                icon: const Icon(Icons.redo_rounded),
              ),
            ],
          ),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'Altre azioni',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(value: _move, child: const Text('Sposta')),
            PopupMenuItem(value: _delete, child: const Text('Elimina')),
          ],
        ),
      ],
    ),
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _editorFocus.requestFocus(),
              maxLines: null,
              keyboardType: TextInputType.text,
              style: context.text.headlineMedium,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Titolo',
                hintStyle: context.text.headlineMedium!.copyWith(
                  color: context.colors.outline,
                ),
              ),
            ),
          ),
          Expanded(
            child: QuillEditor(
              controller: _editor,
              focusNode: _editorFocus,
              scrollController: _editorScroll,
              config: QuillEditorConfig(
                autoFocus: widget.note == null,
                expands: true,
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                placeholder: 'Scrivi una nota',
                customStyles: _styles(context),
              ),
            ),
          ),
          _FormatBar(controller: _editor),
        ],
      ),
    ),
  );

  DefaultStyles _styles(BuildContext context) {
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
}

/// Formattazione essenziale, sempre sopra la tastiera.
class _FormatBar extends StatelessWidget {
  const _FormatBar({required this.controller});

  final QuillController controller;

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
