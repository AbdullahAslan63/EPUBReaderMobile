import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import 'reader_controller.dart';
import 'stitch_scrubber.dart';

/// Üst ve alt denetimler. Rengini uygulamadan değil sayfadan alır.
class ReaderChrome extends StatelessWidget {
  const ReaderChrome({
    super.key,
    required this.controller,
    required this.visible,
    required this.onContents,
    required this.onSearch,
    required this.onBookmark,
    required this.onAppearance,
  });

  final ReaderController controller;
  final ValueNotifier<bool> visible;
  final VoidCallback onContents;
  final VoidCallback onSearch;
  final VoidCallback onBookmark;
  final VoidCallback onAppearance;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: visible,
      builder: (context, shown, _) => IgnorePointer(
        ignoring: !shown,
        child: ExcludeSemantics(
          excluding: !shown,
          child: Column(
            children: [
              _Sliding(
                shown: shown,
                from: const Offset(0, -1),
                child: _TopBar(title: controller.book.title),
              ),
              const Spacer(),
              _Sliding(
                shown: shown,
                from: const Offset(0, 1),
                child: _BottomBar(chrome: this),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sliding extends StatelessWidget {
  const _Sliding({
    required this.shown,
    required this.from,
    required this.child,
  });

  final bool shown;
  final Offset from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSlide(
    offset: shown ? Offset.zero : from,
    duration: AppTokens.motion(context, AppTokens.chromeAnim),
    curve: Curves.easeOutCubic,
    child: child,
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ShelfTheme.of(context).raised,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 20, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Kitaplığa dön',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.chrome});

  final ReaderChrome chrome;

  @override
  Widget build(BuildContext context) {
    final controller = chrome.controller;
    return Material(
      color: ShelfTheme.of(context).raised,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ValueListenableBuilder(
                  valueListenable: controller.returnTo,
                  builder: (context, place, _) => place == null
                      ? const SizedBox(height: 12)
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: TextButton.icon(
                              onPressed: controller.goBack,
                              icon: const Icon(Icons.undo, size: 20),
                              label: Text(
                                'Önceki yere dön '
                                '(%${(place.percent * 100).round()})',
                              ),
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: ListenableBuilder(
                    listenable: Listenable.merge([
                      controller.position,
                      controller.stops,
                      controller.locationsReady,
                    ]),
                    builder: (context, _) => StitchScrubber(
                      value: controller.position.value.percent,
                      stops: controller.stops.value,
                      onSeek: controller.locationsReady.value
                          ? controller.goToPercent
                          : null,
                    ),
                  ),
                ),
                Row(
                  children: [
                    _ChromeButton(
                      icon: Icons.format_list_bulleted,
                      label: 'İçindekiler',
                      onTap: chrome.onContents,
                    ),
                    _ChromeButton(
                      icon: Icons.search,
                      label: 'Ara',
                      onTap: chrome.onSearch,
                    ),
                    _ChromeButton(
                      icon: Icons.bookmark_add_outlined,
                      label: 'İşaretle',
                      onTap: chrome.onBookmark,
                    ),
                    _ChromeButton(
                      icon: Icons.format_size,
                      label: 'Görünüm',
                      onTap: chrome.onAppearance,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChromeButton extends StatelessWidget {
  const _ChromeButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                Icon(icon),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.3),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
