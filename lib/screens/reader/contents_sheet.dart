import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';

import '../../utils/turkish_text.dart';
import '../../widgets/search_field.dart';
import '../../widgets/siraze_band.dart';

/// İçindekiler; etkin bölüm şirazeyle işaretlidir. Seçilen bölümü döndürür.
class ContentsSheet extends StatefulWidget {
  const ContentsSheet({super.key, required this.chapters, this.active});

  final List<EpubChapter> chapters;
  final EpubChapter? active;

  @override
  State<ContentsSheet> createState() => _ContentsSheetState();
}

class _ContentsSheetState extends State<ContentsSheet> {
  static const _rowHeight = 52.0;
  final _search = TextEditingController();
  late final _rows = _flatten(widget.chapters, 0);
  late final _scroll = ScrollController(initialScrollOffset: _offsetOfActive());

  static List<(EpubChapter, int)> _flatten(
    List<EpubChapter> chapters,
    int depth,
  ) => [
    for (final chapter in chapters) ...[
      (chapter, depth),
      ..._flatten(chapter.subitems, depth + 1),
    ],
  ];

  double _offsetOfActive() {
    final index = _rows.indexWhere((row) => identical(row.$1, widget.active));
    return index < 4 ? 0 : (index - 3) * _rowHeight;
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final key = turkishSearchKey(_search.text);
    final rows = key.isEmpty
        ? _rows
        : _rows
              .where((row) => turkishSearchKey(row.$1.title).contains(key))
              .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 4),
            child: Text('İçindekiler', style: theme.textTheme.titleLarge),
          ),
          if (_rows.length > 12)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SearchField(
                controller: _search,
                hint: 'Bölüm ara',
                onChanged: (_) => setState(() {}),
              ),
            ),
          Expanded(
            child: rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _rows.isEmpty
                          ? 'Bu kitabın içindekiler listesi yok.'
                          : 'Eşleşen bölüm yok.',
                      style: theme.textTheme.bodyLarge,
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.only(top: 8, bottom: 24),
                    itemCount: rows.length,
                    itemBuilder: (context, index) => _ChapterRow(
                      chapter: rows[index].$1,
                      depth: rows[index].$2,
                      active: identical(rows[index].$1, widget.active),
                      minHeight: _rowHeight,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.chapter,
    required this.depth,
    required this.active,
    required this.minHeight,
  });

  final EpubChapter chapter;
  final int depth;
  final bool active;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = chapter.title.trim();
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: () => Navigator.pop(context, chapter),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 5,
                child: active
                    ? const SirazeBand(axis: Axis.vertical, thickness: 5)
                    : null,
              ),
              Expanded(
                child: Container(
                  constraints: BoxConstraints(minHeight: minHeight),
                  alignment: Alignment.centerLeft,
                  padding: EdgeInsets.fromLTRB(
                    15 + 18.0 * depth.clamp(0, 4),
                    8,
                    20,
                    8,
                  ),
                  child: Text(
                    title.isEmpty ? 'Adsız bölüm' : title,
                    style: active || depth == 0
                        ? text.titleMedium
                        : text.bodyLarge,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
