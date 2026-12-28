import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';

import '../../utils/turkish_text.dart';
import '../../widgets/search_field.dart';
import 'reader_controller.dart';

/// Son arama; panel kapanıp açılınca sonuçlar yerinde kalır.
class BookSearchMemory {
  String query = '';
  List<EpubSearchResult>? results;
}

/// Kitap içi arama. Seçilen sonucun CFI'sini döndürür.
class BookSearchSheet extends StatefulWidget {
  const BookSearchSheet({
    super.key,
    required this.controller,
    required this.memory,
  });

  final ReaderController controller;
  final BookSearchMemory memory;

  @override
  State<BookSearchSheet> createState() => _BookSearchSheetState();
}

class _BookSearchSheetState extends State<BookSearchSheet> {
  late final _text = TextEditingController(text: widget.memory.query);
  var _searching = false;
  String? _message;
  var _run = 0;
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    _text.dispose();
    super.dispose();
  }

  /// Yazmaya ara verilince arar; her harfte kitabın tamamı taranmaz.
  void _changed(String value) {
    _typing?.cancel();
    final query = value.trim();
    if (value.isEmpty) {
      _run++;
      setState(() {
        widget.memory
          ..query = ''
          ..results = null;
        _searching = false;
        _message = null;
      });
    } else if (query.length > 2 && query != widget.memory.query) {
      _typing = Timer(
        const Duration(milliseconds: 500),
        () => unawaited(_search(value)),
      );
    }
  }

  Future<void> _search(String raw) async {
    _typing?.cancel();
    final query = raw.trim();
    final run = ++_run;
    if (query.length < 2) {
      setState(() {
        widget.memory.results = null;
        _searching = false;
        _message = 'En az iki harf yazın.';
      });
      return;
    }
    setState(() {
      _searching = true;
      _message = null;
    });
    try {
      final results = await widget.controller.search(query);
      if (!mounted || run != _run) return;
      setState(() {
        widget.memory
          ..query = query
          ..results = results;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || run != _run) return;
      setState(() {
        _searching = false;
        _message = 'Arama tamamlanamadı. Yeniden deneyin.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final results = widget.memory.results;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: SearchField(
              controller: _text,
              hint: 'Kitapta ara',
              autofocus: results == null,
              onChanged: _changed,
              onSubmitted: _search,
            ),
          ),
          SizedBox(
            height: 3,
            child: _searching ? const LinearProgressIndicator() : null,
          ),
          if (_message != null || (!_searching && results != null))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text(
                _message ??
                    (results!.isEmpty
                        ? '“${widget.memory.query}” bu kitapta geçmiyor.'
                        : '${results.length} sonuç'),
                style: text.bodyMedium,
              ),
            ),
          Expanded(
            child: _searching || results == null
                ? const SizedBox.shrink()
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: results.length,
                    itemBuilder: (context, index) => _ResultRow(
                      result: results[index],
                      query: widget.memory.query,
                      chapter: widget.controller.chapterTitleAt(
                        results[index].cfi,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.result,
    required this.query,
    required this.chapter,
  });

  final EpubSearchResult result;
  final String query;
  final String? chapter;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final excerpt = result.excerpt.replaceAll(RegExp(r'\s+'), ' ').trim();
    return InkWell(
      onTap: () => Navigator.pop(context, result.cfi),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (chapter?.isNotEmpty ?? false)
              Text(chapter!, style: text.labelMedium),
            Text.rich(
              TextSpan(children: highlightMatches(excerpt, query)),
              style: text.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

/// Eşleşen sözcüğü kalın yazar; harf eşleşmesi Türkçe arama anahtarıyladır.
List<TextSpan> highlightMatches(String text, String query) {
  final key = turkishSearchKey(query);
  if (key.isEmpty) return [TextSpan(text: text)];
  // Anahtar tek tek harflerden kurulur; her harfin metindeki yeri saklanır.
  final folded = StringBuffer();
  final origin = <int>[];
  for (var i = 0; i < text.length; i++) {
    final part = text[i] == ' ' ? ' ' : turkishSearchKey(text[i]);
    for (var k = 0; k < part.length; k++) {
      origin.add(i);
    }
    folded.write(part);
  }
  final haystack = folded.toString();
  final spans = <TextSpan>[];
  var from = 0;
  var at = haystack.indexOf(key);
  while (at >= 0) {
    final start = origin[at];
    final end = origin[at + key.length - 1] + 1;
    if (start > from) spans.add(TextSpan(text: text.substring(from, start)));
    spans.add(
      TextSpan(
        text: text.substring(start, end),
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontVariations: [FontVariation('wght', 800)],
        ),
      ),
    );
    from = end;
    at = haystack.indexOf(key, at + key.length);
  }
  if (from < text.length) spans.add(TextSpan(text: text.substring(from)));
  return spans;
}
