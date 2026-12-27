import 'package:flutter/material.dart';

/// Logo sungguhan yang bisa dituju splash.
class SplashTargets {
  final _states = <_SplashTargetState>[];

  /// Tempat logo yang sedang terlihat, dalam koordinat [ancestor].
  Rect? find(RenderBox ancestor) {
    for (final state in _states.reversed) {
      if (!state._visible) continue;
      final box = state.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) continue;
      final rect = box.localToGlobal(Offset.zero, ancestor: ancestor) & box.size;
      if ((Offset.zero & ancestor.size).overlaps(rect)) return rect;
    }
    return null;
  }
}

/// [notifier] true selagi splash menutupi aplikasi.
class SplashScope extends InheritedNotifier<ValueNotifier<bool>> {
  const SplashScope(
      {super.key, required this.targets, required super.notifier, required super.child});

  final SplashTargets targets;
}

/// Disembunyikan selama splash menutupi aplikasi, agar logo tidak tampil ganda.
class SplashTarget extends StatefulWidget {
  const SplashTarget({super.key, required this.child});

  final Widget child;

  @override
  State<SplashTarget> createState() => _SplashTargetState();
}

class _SplashTargetState extends State<SplashTarget> {
  SplashTargets? _targets;
  bool _visible = true;
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = Visibility.of(context);
    final scope = context.dependOnInheritedWidgetOfExactType<SplashScope>();
    _covered = scope?.notifier?.value ?? false;
    if (scope?.targets == _targets) return;
    _targets?._states.remove(this);
    _targets = scope?.targets?.._states.add(this);
  }

  @override
  void dispose() {
    _targets?._states.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(opacity: _covered ? 0 : 1, child: widget.child);
}

/// Jalankan [action] begitu splash hilang. False bila tidak sedang tertutup
/// splash: pemanggil menjalankannya sendiri.
bool afterReveal(BuildContext context, VoidCallback action) {
  final cover = context.getInheritedWidgetOfExactType<SplashScope>()?.notifier;
  if (cover == null || !cover.value) return false;
  void listen() {
    if (cover.value) return;
    cover.removeListener(listen);
    action();
  }

  cover.addListener(listen);
  return true;
}
