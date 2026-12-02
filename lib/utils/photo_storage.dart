import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_tokens.dart';

const String photoBucket = 'pod_images';
const int _signedUrlTtlSeconds = 3600;
const Duration _refreshMargin = Duration(minutes: 5);

const _publicMarker = '/storage/v1/object/public/$photoBucket/';
const _signMarker = '/storage/v1/object/sign/$photoBucket/';

/// Mengubah nilai yang tersimpan (path storage, URL publik lama, URL signed)
/// menjadi path di bucket. Null jika bukan referensi storage.
String? storagePathFromValue(String? v) {
  if (v == null || v.isEmpty) return null;
  if (v.startsWith('http')) {
    for (final marker in [_publicMarker, _signMarker]) {
      final i = v.indexOf(marker);
      if (i >= 0) {
        var path = v.substring(i + marker.length);
        final q = path.indexOf(RegExp(r'[?#]'));
        if (q >= 0) path = path.substring(0, q);
        if (path.isEmpty) return null;
        return Uri.decodeComponent(path);
      }
    }
    return null;
  }
  if (v.startsWith('/') || v.startsWith('file://')) return null;
  return v;
}

/// True jika nilai adalah file lokal (perlu diupload).
bool isLocalFile(String? v) =>
    v != null && (v.startsWith('/') || v.startsWith('file://'));

class _CachedUrl {
  final String url;
  final DateTime expiresAt;
  _CachedUrl(this.url, this.expiresAt);
}

/// Resolver signed URL dengan cache memori dan dedupe request.
class SignedUrlResolver {
  SignedUrlResolver._() : _fetcher = null;
  static final SignedUrlResolver instance = SignedUrlResolver._();

  /// Instance terpisah dengan fungsi fetch sendiri (untuk pengujian).
  @visibleForTesting
  SignedUrlResolver.withFetcher(Future<String> Function(String path) fetcher)
      : _fetcher = fetcher;

  final Future<String> Function(String path)? _fetcher;

  final Map<String, _CachedUrl> _cache = {};
  final Map<String, Future<String>> _inflight = {};

  Future<String> resolve(String path) {
    final cached = _cache[path];
    if (cached != null &&
        DateTime.now().isBefore(cached.expiresAt.subtract(_refreshMargin))) {
      return Future.value(cached.url);
    }
    return _inflight[path] ??= _fetch(path).whenComplete(() {
      // Block body on purpose: returning the removed Future here would make
      // whenComplete wait on itself and never complete.
      _inflight.remove(path);
    });
  }

  Future<String> _fetch(String path) async {
    final url = await (_fetcher?.call(path) ??
        Supabase.instance.client.storage
            .from(photoBucket)
            .createSignedUrl(path, _signedUrlTtlSeconds));
    _cache[path] = _CachedUrl(
        url, DateTime.now().add(const Duration(seconds: _signedUrlTtlSeconds)));
    return url;
  }

  void clear() {
    _cache.clear();
  }
}

/// Menampilkan foto dari nilai tersimpan: file lokal atau path/URL storage.
class StoragePhoto extends StatefulWidget {
  final String value;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget? placeholder;
  final Widget? errorWidget;

  const StoragePhoto({
    super.key,
    required this.value,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
  });

  /// Pencarian disk cache dan resolver; bisa diganti di pengujian.
  @visibleForTesting
  static Future<FileInfo?> Function(String path) cacheLookup =
      (path) => DefaultCacheManager().getFileFromCache(path);
  @visibleForTesting
  static SignedUrlResolver resolver = SignedUrlResolver.instance;

  @override
  State<StoragePhoto> createState() => _StoragePhotoState();
}

class _StoragePhotoState extends State<StoragePhoto> {
  Future<String>? _future;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(StoragePhoto old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _prepare();
  }

  void _prepare() {
    final path = isLocalFile(widget.value) ? null : storagePathFromValue(widget.value);
    _future = path == null ? null : _source(path);
  }

  /// Disk cache first (keyed by storage path, works offline), else a fresh
  /// signed URL. A cache hit is returned as `file:<path>`.
  static Future<String> _source(String path) async {
    final cached = await StoragePhoto.cacheLookup(path);
    if (cached != null) return 'file:${cached.file.path}';
    return StoragePhoto.resolver.resolve(path);
  }

  Widget get _error =>
      widget.errorWidget ??
      Center(
          child: Icon(Icons.broken_image_outlined,
              color: Theme.of(context).extension<AppTokens>()?.textSecondary));

  Widget get _loading =>
      widget.placeholder ??
      ColoredBox(
          color: Theme.of(context).extension<AppTokens>()?.surfaceRaised ??
              Colors.transparent,
          child: const SizedBox.expand());

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, constraints) {
      final w = widget.width ??
          (constraints.hasBoundedWidth ? constraints.maxWidth : null);
      final cacheW = w == null || !w.isFinite ? null : (w * dpr).round();
      if (isLocalFile(v)) {
        final path = v.startsWith('file://') ? Uri.parse(v).toFilePath() : v;
        return Image.file(File(path),
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
            cacheWidth: cacheW,
            errorBuilder: (_, _, _) => _error);
      }
      final future = _future;
      final key = storagePathFromValue(v);
      if (future == null || key == null) return _error;
      return FutureBuilder<String>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return _error;
          if (!snap.hasData) return _loading;
          final src = snap.data!;
          if (src.startsWith('file:')) {
            return Image.file(File(src.substring(5)),
                fit: widget.fit,
                width: widget.width,
                height: widget.height,
                cacheWidth: cacheW,
                errorBuilder: (_, _, _) => _error);
          }
          return CachedNetworkImage(
            imageUrl: snap.data!,
            cacheKey: key,
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
            memCacheWidth: cacheW,
            fadeInDuration: const Duration(milliseconds: 150),
            fadeOutDuration: Duration.zero,
            placeholder: (_, _) => _loading,
            errorWidget: (_, _, _) => _error,
          );
        },
      );
    });
  }
}
