import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../domain/controllers/library_controller.dart';
import '../../domain/models/bookmark.dart';
import '../../domain/models/reader_settings.dart';
import '../localization/app_strings.dart';
import '../theme/eink_theme.dart';

/// Hides status/navigation bars in immersive mode so the page gets the full screen.
void setImmersiveSystemUi(bool immersive) {
  SystemChrome.setEnabledSystemUIMode(
    immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
  );
}

/// Android intercepts volume keys natively (MainActivity) so they work even while
/// the EPUB WebView has focus; Flutter's key events never see them there.
const _volumeKeys = MethodChannel('epub_ink_reader/volume_keys');

/// Behavior shared by both readers: screen kept awake, volume/page keys and
/// edge taps turn pages, immersive toggle, and periodic e-ink full refresh.
mixin ReaderBehavior<T extends StatefulWidget> on State<T> {
  LibraryController get libraryController;

  /// Go one page forward (1) or back (-1).
  void turnPage(int direction);

  bool isImmersive = false;
  bool _flashing = false;
  int _pageTurns = 0;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    HardwareKeyboard.instance.addHandler(_onKey);
    _volumeKeys.setMethodCallHandler((call) async {
      if (call.method == 'turn' && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        turnPage(call.arguments as int);
      }
    });
    _setVolumeKeysEnabled(true);
  }

  static void _setVolumeKeysEnabled(bool enabled) {
    // MissingPluginException off Android: nothing to intercept there.
    _volumeKeys.invokeMethod('setEnabled', enabled).catchError((_) {});
  }

  @override
  void dispose() {
    _setVolumeKeysEnabled(false);
    _volumeKeys.setMethodCallHandler(null);
    HardwareKeyboard.instance.removeHandler(_onKey);
    WakelockPlus.disable();
    if (isImmersive) setImmersiveSystemUi(false);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    // Leave keys alone while a sheet/dialog is on top of the reader.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final key = event.logicalKey;
    final direction = (key == LogicalKeyboardKey.audioVolumeDown || key == LogicalKeyboardKey.pageDown)
        ? 1
        : (key == LogicalKeyboardKey.audioVolumeUp || key == LogicalKeyboardKey.pageUp)
            ? -1
            : 0;
    if (direction == 0) return false;
    if (event is! KeyUpEvent) turnPage(direction);
    return true; // handled: the system volume does not change
  }

  void toggleImmersive() {
    setState(() => isImmersive = !isImmersive);
    setImmersiveSystemUi(isImmersive);
  }

  /// [x] is the tap position across the page, 0 (left) to 1 (right).
  /// Left 30% = previous page, right 30% = next page, middle = toggle immersive.
  void handleTap(double x) {
    if (x < 0.3) {
      turnPage(-1);
    } else if (x > 0.7) {
      turnPage(1);
    } else {
      toggleImmersive();
    }
  }

  void handleTapUp(TapUpDetails details, double width) => handleTap(details.localPosition.dx / width);

  /// Call after every page turn; flashes black every N turns to clear ghosting.
  void onPageTurned() {
    final every = libraryController.readerSettings.refreshEvery;
    if (every <= 0 || ++_pageTurns % every != 0) return;
    setState(() => _flashing = true);
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _flashing = false);
    });
  }

  Widget withRefreshOverlay(Widget child) => Stack(
        children: [
          child,
          if (_flashing) const Positioned.fill(child: ColoredBox(color: EInkTheme.refreshFlash)),
        ],
      );
}

/// Reader action icons under the app bar; scrolls sideways when they don't fit
/// (narrow phones, folded cover screens, long translated tooltips don't matter).
class ReaderToolbar extends StatelessWidget implements PreferredSizeWidget {
  const ReaderToolbar({super.key, required this.children});

  final List<Widget> children;

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: preferredSize.height,
        child: Center(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );
}

class ReaderErrorView extends StatelessWidget {
  const ReaderErrorView({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title, style: const TextStyle(fontSize: 16))),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(AppStrings.of(context).cannotOpenBook, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class BookmarkList extends StatelessWidget {
  const BookmarkList({
    super.key,
    required this.bookmarks,
    required this.onTap,
    required this.onDelete,
  });

  final List<Bookmark> bookmarks;
  final void Function(Bookmark) onTap;
  final void Function(Bookmark) onDelete;

  @override
  Widget build(BuildContext context) {
    if (bookmarks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(AppStrings.of(context).noBookmarks)),
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      itemCount: bookmarks.length,
      itemBuilder: (context, index) {
        final b = bookmarks[index];
        return ListTile(
          leading: const Icon(Icons.bookmark_outline),
          title: Text(b.label, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(b.createdAt.toString().substring(0, 16)),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => onDelete(b),
          ),
          onTap: () => onTap(b),
        );
      },
    );
  }
}

/// Opens the reading settings as a bottom sheet over the reader.
void showReaderSettingsSheet(BuildContext context, LibraryController controller) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ReaderSettingsControls(controller: controller),
      ),
    ),
  );
}

/// Every reading setting; used by the Settings tab and the in-reader "Aa" sheet.
class ReaderSettingsControls extends StatelessWidget {
  const ReaderSettingsControls({super.key, required this.controller});

  final LibraryController controller;

  static const _refreshOptions = [0, 5, 10, 20];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.readerSettings;
        final strings = AppStrings.of(context);
        void update(ReaderSettings s) => controller.updateReaderSettings(s);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.readingSettings, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Text(strings.theme),
            Wrap(
              spacing: 8,
              children: [
                for (final theme in ReaderThemePreset.values)
                  ChoiceChip(
                    label: Text(strings.themeName(theme)),
                    selected: settings.theme == theme,
                    onSelected: (_) => update(settings.copyWith(theme: theme)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(strings.font),
            Wrap(
              spacing: 8,
              children: [
                for (final font in ReaderFont.values)
                  ChoiceChip(
                    label: Text(strings.fontName(font)),
                    selected: settings.font == font,
                    onSelected: (_) => update(settings.copyWith(font: font)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(strings.fontSize(settings.fontSize)),
            Slider(
              value: settings.fontSize,
              min: 14,
              max: 28,
              divisions: 14,
              onChanged: (v) => update(settings.copyWith(fontSize: v)),
            ),
            Text(strings.lineHeight(settings.lineHeight)),
            Slider(
              value: settings.lineHeight,
              min: 1.2,
              max: 2.0,
              divisions: 8,
              onChanged: (v) => update(settings.copyWith(lineHeight: v)),
            ),
            Text(strings.margin(settings.margin)),
            Slider(
              value: settings.margin,
              min: 0,
              max: 48,
              divisions: 6,
              onChanged: (v) => update(settings.copyWith(margin: v)),
            ),
            Text(strings.refreshEvery(settings.refreshEvery)),
            Wrap(
              spacing: 8,
              children: [
                for (final n in _refreshOptions)
                  ChoiceChip(
                    label: Text(n == 0 ? strings.off : '$n'),
                    selected: settings.refreshEvery == n,
                    onSelected: (_) => update(settings.copyWith(refreshEvery: n)),
                  ),
              ],
            ),
            Text(strings.ttsRate(settings.ttsRate)),
            Slider(
              value: settings.ttsRate,
              min: 0.25,
              max: 1.0,
              divisions: 6,
              onChanged: (v) => update(settings.copyWith(ttsRate: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.pdfPageMode),
              value: settings.pdfPageMode,
              onChanged: (v) => update(settings.copyWith(pdfPageMode: v)),
            ),
          ],
        );
      },
    );
  }
}
