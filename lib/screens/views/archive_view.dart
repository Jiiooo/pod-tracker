import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/pod_config.dart';
import '../../providers/pod_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_tokens.dart';
import '../../utils/ui_helpers.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/first_load.dart';
import '../../widgets/pod_refresh.dart';
import '../add_config_screen.dart';
import '../widgets/tag_filter_bar.dart';
import '../../utils/display_names.dart';
import '../../utils/language.dart';

class ArchiveView extends StatelessWidget {
  const ArchiveView({super.key});

  @override
  Widget build(BuildContext context) {
    final archived = context
        .select<PodProvider, List<PodConfig>>((p) => p.archivedConfigs);

    final filtering = context
        .select<PodProvider, bool>((p) => p.selectedTags.isNotEmpty);

    final loaded = context.select<PodProvider, bool>((p) => p.hasLoaded);
    final failed = context.select<PodProvider, bool>((p) => p.syncFailed);
    final unknown = !loaded &&
        context.select<PodProvider, bool>((p) => p.configs.isEmpty);
    final provider = context.read<PodProvider>();
    if (unknown && !failed) {
      return FirstLoad(shape: LoadShape.archive, onRetry: provider.retry);
    }

    final Widget body = unknown
        ? const SyncFailedState()
        : archived.isEmpty && filtering
        ? EmptyState(
            icon: Icons.filter_alt_off_rounded,
            title: tr('Tidak ada yang cocok', 'Nothing matches'),
            message: tr('Tidak ada arsip dengan rasa ini. Pilih "Semua".', 'No archived pods with this flavor. Pick "All".'),
          )
        : archived.isEmpty
        ? EmptyState(
            icon: Icons.inventory_2_outlined,
            title: tr('Arsip kosong', 'Archive is empty'),
            message: tr('Pod yang kamu arsipkan dari Tracker tersimpan aman di sini.', 'Pods you archive from Tracker are kept here.'),
          )
        : ListView.builder(
            itemCount: archived.length,
            padding: EdgeInsets.fromLTRB(
                Sp.l, Sp.s, Sp.l, Sp.l + MediaQuery.paddingOf(context).bottom),
            itemBuilder: (ctx, i) => Padding(
              padding: const EdgeInsets.only(bottom: Sp.s),
              child: _ArchiveTile(
                  key: ValueKey(archived[i].id), config: archived[i]),
            ),
          );

    return Column(children: [
      const TagFilterBar(),
      Expanded(
        child: PodRefresh(
          onRefresh: () => provider.syncData(fresh: true),
          child: body,
        ),
      ),
    ]);
  }
}

class _ArchiveTile extends StatelessWidget {
  final PodConfig config;
  const _ArchiveTile({super.key, required this.config});

  void _confirmDelete(BuildContext context) {
    final provider = context.read<PodProvider>();
    final t = context.tokens;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Hapus permanen?', 'Delete permanently?')),
        content: Text(tr('"${config.liquidName}" akan dihapus dan tidak bisa dikembalikan.',
            '"${config.liquidName}" will be deleted. You can\'t undo this.')),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: t.textSecondary),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Batal', 'Cancel'))),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: t.danger),
            onPressed: () {
              Navigator.pop(ctx);
              provider.deleteConfig(config.id);
              showActionAnimation(context, tr('Dihapus permanen', 'Deleted'),
                  Icons.delete_outline_rounded, t.danger);
            },
            child: Text(tr('Hapus', 'Delete')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final provider = context.read<PodProvider>();
    final subtitle = [
      deviceLabel(config.deviceName),
      if (config.totalPrice > 0) formatRupiah(config.totalPrice),
    ].join(' • ');
    return AppCard(
      padding: const EdgeInsets.only(left: Sp.l, top: Sp.xs, bottom: Sp.xs),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(config.liquidName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall),
              const SizedBox(height: 2),
              Text(subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                      fontSize: 13, fontFeatures: AppTokens.tabular)),
              const SizedBox(height: Sp.xs),
              Row(children: [
                RatingStars(config.flavorRating, size: 14),
                if (config.notes.trim().isNotEmpty) ...[
                  const SizedBox(width: Sp.s),
                  Icon(Icons.sticky_note_2_outlined,
                      size: 14, color: t.textSecondary),
                ],
              ]),
            ],
          ),
        ),
        IconButton(
          tooltip: tr('Pakai lagi', 'Use again'),
          icon: const Icon(Icons.content_copy_rounded, size: 20),
          color: context.scheme.primary,
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => AddConfigScreen(prefillFrom: config))),
        ),
        IconButton(
          tooltip: tr('Kembalikan ke Tracker', 'Restore to Tracker'),
          icon: const Icon(Icons.unarchive_rounded, size: 20),
          color: t.success,
          onPressed: () {
            provider.restoreConfig(config.id);
            showActionAnimation(context, tr('Data dikembalikan!', 'Restored!'),
                Icons.unarchive_rounded, t.success);
          },
        ),
        IconButton(
          tooltip: tr('Hapus permanen', 'Delete permanently'),
          icon: const Icon(Icons.delete_outline_rounded, size: 20),
          color: t.danger,
          onPressed: () => _confirmDelete(context),
        ),
      ]),
    );
  }
}
