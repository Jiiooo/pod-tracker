import 'package:flutter/widgets.dart';

/// Keputusan pengguna: animasi tetap berjalan walau Android diatur "hapus
/// animasi". Binding ini membuat semua AnimationController framework (rute,
/// sheet, animasi implisit) tidak memendekkan durasinya.
class AppBinding extends WidgetsFlutterBinding {
  static AppBinding? _instance;

  static void ensureInitialized() => _instance ??= AppBinding();

  @override
  bool get disableAnimations => false;
}
