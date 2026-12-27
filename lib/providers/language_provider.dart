import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import '../utils/language.dart';
import 'theme_provider.dart';

/// Pilihan bahasa per perangkat di Hive box `settings`: tetap ada setelah keluar akun.
class LanguageProvider extends ChangeNotifier {
  static const String key = 'language';

  LanguageProvider() {
    appLanguage = _box == null ? AppLanguage.id : parseLanguage(_box!.get(key));
  }

  Box? get _box => Hive.isBoxOpen(ThemeProvider.boxName)
      ? Hive.box(ThemeProvider.boxName)
      : null;

  void setLanguage(AppLanguage language) {
    if (language == appLanguage) return;
    appLanguage = language;
    _box?.put(key, language.name);
    notifyListeners();
  }
}

/// Sesudah bahasa diganti, membangun ulang semua widget di bawahnya, juga yang
/// `const`. Tanpa mengganti key, jadi rute, gulir, dan isian tetap.
class LanguageRebuild extends StatefulWidget {
  const LanguageRebuild({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<LanguageRebuild> createState() => _LanguageRebuildState();
}

class _LanguageRebuildState extends State<LanguageRebuild> {
  LanguageProvider? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<LanguageProvider?>(context, listen: false);
    if (provider == _provider) return;
    _provider?.removeListener(_rebuild);
    _provider = provider?..addListener(_rebuild);
  }

  @override
  void dispose() {
    _provider?.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    visit(context as Element);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
