import 'package:flutter/material.dart';

import '../../domain/controllers/library_controller.dart';
import '../layout/responsive.dart';
import '../onboarding/feature_tours.dart';
import '../screens/library_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/sources_screen.dart';
import '../localization/app_strings.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key, required this.libraryController});

  final LibraryController libraryController;

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;

  late final _screens = [
    LibraryScreen(controller: widget.libraryController),
    SourcesScreen(controller: widget.libraryController),
    SettingsScreen(controller: widget.libraryController, onReplayTour: _replayTour),
  ];

  @override
  void initState() {
    super.initState();
    _startHomeTour();
  }

  void _startHomeTour() => maybeShowTour(context, widget.libraryController, TourIds.home, homeTour);

  /// From Settings: reset every tour and replay the home one on the Library tab.
  Future<void> _replayTour() async {
    await widget.libraryController.resetTours();
    if (!mounted) return;
    setState(() => _currentIndex = 0);
    _startHomeTour();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final destinations = [
      (icon: const Icon(Icons.library_books), label: strings.library),
      (icon: Icon(Icons.folder_copy, key: TourKeys.sourcesTab), label: strings.sources),
      (icon: Icon(Icons.settings, key: TourKeys.settingsTab), label: strings.settings),
    ];
    final body = _screens[_currentIndex];
    void select(int index) {
      setState(() => _currentIndex = index);
      if (index == 1) maybeShowTour(context, widget.libraryController, TourIds.sources, sourcesTour);
    }

    // Phones: bottom bar. Tablets, unfolded foldables, desktop: side rail.
    if (windowSizeOf(context) == WindowSize.compact) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.appTitle)),
        body: body,
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: select,
          items: [
            for (final d in destinations) BottomNavigationBarItem(icon: d.icon, label: d.label),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(strings.appTitle)),
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              selectedIndex: _currentIndex,
              onDestinationSelected: select,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations) NavigationRailDestination(icon: d.icon, label: Text(d.label)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
