import 'package:flutter/material.dart';

import '../../domain/controllers/library_controller.dart';
import '../layout/responsive.dart';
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
    SettingsScreen(controller: widget.libraryController),
  ];

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final destinations = [
      (icon: Icons.library_books, label: strings.library),
      (icon: Icons.folder_copy, label: strings.sources),
      (icon: Icons.settings, label: strings.settings),
    ];
    final body = _screens[_currentIndex];
    void select(int index) => setState(() => _currentIndex = index);

    // Phones: bottom bar. Tablets, unfolded foldables, desktop: side rail.
    if (windowSizeOf(context) == WindowSize.compact) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.appTitle)),
        body: body,
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: select,
          items: [
            for (final d in destinations) BottomNavigationBarItem(icon: Icon(d.icon), label: d.label),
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
                for (final d in destinations) NavigationRailDestination(icon: Icon(d.icon), label: Text(d.label)),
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
