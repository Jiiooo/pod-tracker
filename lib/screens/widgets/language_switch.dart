import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/language_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_tokens.dart';
import '../../utils/language.dart';

/// Pilihan bahasa kecil di layar Masuk. Nama bahasa tidak diterjemahkan.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    Widget option(AppLanguage value, String label) {
      final selected = appLanguage == value;
      return MergeSemantics(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          selected: selected,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: Sp.m),
              backgroundColor: selected ? t.surfaceRaised : null,
              foregroundColor:
                  selected ? context.scheme.onSurface : t.textSecondary,
              textStyle: context.text.labelLarge?.copyWith(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
            ),
            onPressed: () =>
                context.read<LanguageProvider>().setLanguage(value),
            child: Text(label),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: tr('Pilihan bahasa', 'Language choice'),
      child: Wrap(children: [
        option(AppLanguage.id, 'Indonesia'),
        option(AppLanguage.en, 'English'),
      ]),
    );
  }
}
