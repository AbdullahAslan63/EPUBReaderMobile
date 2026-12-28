import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Uygulamanın o anki parlaklığından panelin temasını kurar.
typedef SheetTheme = ThemeData Function(Brightness app);

/// Alt panel çerçevesi: klavye ve güvenli alan payıyla, uzunsa kayar.
/// [theme] her çizimde sorulur; sistem teması değişince açık panel de değişir.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  SheetTheme? theme,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    backgroundColor: theme == null ? null : Colors.transparent,
    builder: (context) {
      final body = Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(top: false, child: Builder(builder: builder)),
      );
      if (theme == null) return body;
      final data = theme(Theme.of(context).brightness);
      return Theme(
        data: data,
        child: Material(
          color: data.extension<ShelfTheme>()!.raised,
          child: body,
        ),
      );
    },
  );
}

Future<bool> showConfirmSheet({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final result = await showAppSheet<bool>(
    context,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(message, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 20),
          _SheetActions(
            confirmLabel: confirmLabel,
            onConfirm: () => Navigator.pop(context, true),
          ),
        ],
      ),
    ),
  );
  return result ?? false;
}

/// `null` iptal, boş metin notsuz kayıt.
Future<String?> showNoteSheet(
  BuildContext context, {
  required String title,
  String initial = '',
  SheetTheme? theme,
}) {
  return showAppSheet<String>(
    context,
    theme: theme,
    builder: (context) => _FieldsSheet(
      title: title,
      fields: [('Not (isteğe bağlı)', initial, 4)],
      onSave: (values) => Navigator.pop(context, values.single),
    ),
  );
}

/// Başlık ve yazar düzenleme; iptalde `null`.
Future<({String title, String author})?> showBookDetailsSheet(
  BuildContext context, {
  required String title,
  required String author,
}) {
  return showAppSheet<({String title, String author})>(
    context,
    builder: (context) => _FieldsSheet(
      title: 'Kitap bilgileri',
      fields: [('Başlık', title, 2), ('Yazar', author, 1)],
      onSave: (values) =>
          Navigator.pop(context, (title: values[0], author: values[1])),
    ),
  );
}

class _FieldsSheet extends StatefulWidget {
  const _FieldsSheet({
    required this.title,
    required this.fields,
    required this.onSave,
  });

  final String title;

  /// Etiket, ilk değer, en çok satır.
  final List<(String, String, int)> fields;
  final ValueChanged<List<String>> onSave;

  @override
  State<_FieldsSheet> createState() => _FieldsSheetState();
}

class _FieldsSheetState extends State<_FieldsSheet> {
  late final _controllers = [
    for (final field in widget.fields) TextEditingController(text: field.$2),
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() =>
      widget.onSave([for (final field in _controllers) field.text.trim()]);

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          for (var i = 0; i < widget.fields.length; i++) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _controllers[i],
              autofocus: i == 0,
              minLines: 1,
              maxLines: widget.fields[i].$3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: widget.fields[i].$1),
            ),
          ],
          const SizedBox(height: 20),
          _SheetActions(confirmLabel: 'Kaydet', onConfirm: _save),
        ],
      ),
    );
  }
}

class _SheetActions extends StatelessWidget {
  const _SheetActions({required this.confirmLabel, required this.onConfirm});

  final String confirmLabel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return OverflowBar(
      alignment: MainAxisAlignment.end,
      spacing: 8,
      overflowAlignment: OverflowBarAlignment.end,
      children: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: onConfirm, child: Text(confirmLabel)),
      ],
    );
  }
}
