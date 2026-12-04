import 'package:flutter/material.dart';

import '../../domain/controllers/library_controller.dart';
import '../layout/responsive.dart';
import '../localization/app_strings.dart';
import '../widgets/reader_widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.readerSettings;
        final textTheme = Theme.of(context).textTheme;
        final strings = AppStrings.of(context);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(strings.settings, style: textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(strings.language),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final code in AppStrings.supportedLanguageCodes)
                                ChoiceChip(
                                  label: Text(AppStrings.languageNames[code]!),
                                  selected: settings.localeCode == code,
                                  onSelected: (_) =>
                                      controller.updateReaderSettings(settings.copyWith(localeCode: code)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ReaderSettingsControls(controller: controller),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
