import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


// Struktur Data Lokal untuk membaca JSON dari Supabase
class DeviceSetup {
  final String deviceName;
  final List<String> specs;
  DeviceSetup({required this.deviceName, required this.specs});
}

class LiquidCategory {
  final String title;
  final String nicotine;
  final String subtitle;
  final IconData icon;
  final List<DeviceSetup> setups;

  LiquidCategory({
    required this.title, required this.nicotine, required this.subtitle,
    required this.icon, required this.setups,
  });
}

class CatalogProvider extends ChangeNotifier {
  final SupabaseClient _supabase;

  List<LiquidCategory> _catalogs = [];
  int _attempt = 0;
  Future<bool>? _running;
  bool _failed = false;

  List<LiquidCategory> get catalogs => _catalogs;
  bool get isLoading => _running != null;

  /// Percobaan terakhir gagal.
  bool get failed => _failed;

  /// "Coba lagi" di layar gagal: kembali ke tampilan memuat.
  Future<bool> retry() {
    _failed = false;
    return fetchCatalogs(fresh: true);
  }

  /// Parameter opsional hanya untuk pengujian; default-nya global aplikasi.
  CatalogProvider({SupabaseClient? client})
      : _supabase = client ?? Supabase.instance.client {
    fetchCatalogs();
  }

  // Fungsi helper untuk menerjemahkan nama icon dari Supabase menjadi IconData Flutter
  IconData _getIconFromName(String iconName) {
    switch (iconName) {
      case 'water_drop_outlined': return Icons.water_drop_outlined;
      case 'water_drop_rounded': return Icons.water_drop_rounded;
      case 'opacity_rounded': return Icons.opacity_rounded;
      default: return Icons.info_outline;
    }
  }

  Future<bool> fetchCatalogs({bool fresh = false}) {
    final running = _running;
    if (!fresh && running != null) return running;
    final attempt = ++_attempt;
    final future = _fetch(attempt);
    _running = future;
    notifyListeners();
    return future;
  }

  Future<bool> _fetch(int attempt) async {
    var ok = true;
    try {
      // Menarik data dari Supabase, diurutkan berdasarkan sort_order
      final response = await _supabase.from('vape_catalogs').select().order('sort_order', ascending: true);

      final parsed = response.map<LiquidCategory>((data) {
        // Ekstrak list JSON setup menjadi list objek Dart
        var setupsJson = data['setups'] as List<dynamic>;
        List<DeviceSetup> parsedSetups = setupsJson.map((s) => DeviceSetup(
          deviceName: s['deviceName'],
          specs: List<String>.from(s['specs']),
        )).toList();

        return LiquidCategory(
          title: data['title'],
          nicotine: data['nicotine'],
          subtitle: data['subtitle'],
          icon: _getIconFromName(data['icon_name']),
          setups: parsedSetups,
        );
      }).toList();
      if (attempt == _attempt) {
        _catalogs = parsed;
        _failed = false;
      }
    } catch (e) {
      debugPrint('Gagal fetch katalog dari Supabase: $e');
      if (attempt == _attempt) _failed = true;
      ok = attempt != _attempt;
    }
    if (attempt == _attempt) {
      _running = null;
      notifyListeners();
    }
    return ok;
  }
}
