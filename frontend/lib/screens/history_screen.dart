import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/scan_record.dart';
import '../models/segmentation_result.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/history_database_service.dart';
import '../widgets/severity_badge.dart';
import 'result_screen.dart';

enum HistoryFilter {
  all,
  severe,
  moderate,
  mild,
  diseased,
  healthy,
  followUp,
  offline,
}

/// Layar Riwayat Scan Lokal (SQLite) dengan filter tingkat keparahan,
/// pengelompokan tanggal, penanda cek ulang, dan status analisis offline.
class HistoryScreen extends StatefulWidget {
  final String userId;
  final HistoryDatabaseService historyDb;
  final AiDiagnosisService aiService;
  final int refreshToken;
  final HistoryFilter requestedFilter;
  final int filterRequestToken;
  final VoidCallback onHistoryMutated;
  final VoidCallback? onStartScan;
  final VoidCallback? onOpenCatalog;
  final VoidCallback onOpenSettings;

  const HistoryScreen({
    super.key,
    required this.userId,
    required this.historyDb,
    required this.aiService,
    required this.refreshToken,
    this.requestedFilter = HistoryFilter.all,
    this.filterRequestToken = 0,
    required this.onHistoryMutated,
    this.onStartScan,
    this.onOpenCatalog,
    required this.onOpenSettings,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<ScanRecord> _records = const [];
  bool _isLoading = true;
  HistoryFilter _filter = HistoryFilter.all;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _filter = widget.requestedFilter;
    _loadRecords();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadRecords();
    }
    if (oldWidget.filterRequestToken != widget.filterRequestToken) {
      setState(() => _filter = widget.requestedFilter);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    try {
      final list = await widget.historyDb.getAllRecords(userId: widget.userId);
      if (!mounted) return;
      setState(() {
        _records = list;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  int _countFor(HistoryFilter filter) {
    return _records.where((r) => _matchesFilter(r, filter)).length;
  }

  bool _matchesFilter(ScanRecord r, HistoryFilter filter) {
    switch (filter) {
      case HistoryFilter.all:
        return true;
      case HistoryFilter.severe:
        return r.isBananaLeaf && r.severity == SeverityLevel.severe;
      case HistoryFilter.moderate:
        return r.isBananaLeaf && r.severity == SeverityLevel.moderate;
      case HistoryFilter.mild:
        return r.isBananaLeaf && r.severity == SeverityLevel.mild;
      case HistoryFilter.diseased:
        return r.isBananaLeaf && !r.isHealthy;
      case HistoryFilter.healthy:
        return r.isBananaLeaf && r.isHealthy;
      case HistoryFilter.followUp:
        return r.followUpDate != null;
      case HistoryFilter.offline:
        return r.isBananaLeaf && !r.isHealthy && r.isOfflineFallback;
    }
  }

  List<ScanRecord> get _filtered {
    return _records.where((r) {
      if (!_matchesFilter(r, _filter)) return false;

      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final match = r.diseaseName.toLowerCase().contains(q) ||
            r.scientificName.toLowerCase().contains(q) ||
            r.farmerNote.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _openRecord(ScanRecord record) async {
    final origFile = File(record.originalImagePath);
    final overlayFile = File(record.overlayImagePath);

    Uint8List origBytes;
    Uint8List overlayBytes;

    if (await origFile.exists()) {
      origBytes = await origFile.readAsBytes();
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File foto asli tidak ditemukan di perangkat.'),
          ),
        );
      }
      return;
    }

    if (await overlayFile.exists()) {
      overlayBytes = await overlayFile.readAsBytes();
    } else {
      overlayBytes = origBytes;
    }

    if (!mounted) return;
    final action = await Navigator.of(context).push<ResultScreenAction?>(
      MaterialPageRoute(
        builder: (_) => ResultScreen.fromRecord(
          record: record,
          originalBytes: origBytes,
          overlayBytes: overlayBytes,
          aiService: widget.aiService,
          historyDb: widget.historyDb,
          onOpenCatalog: widget.onOpenCatalog,
          onOpenSettings: widget.onOpenSettings,
        ),
      ),
    );
    await _loadRecords();
    widget.onHistoryMutated();

    if (action == ResultScreenAction.rescan) {
      widget.onStartScan?.call();
    }
  }

  Future<void> _confirmDelete(ScanRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Riwayat Scan?'),
        content: Text(
          'Hasil scan "${record.diseaseName}" beserta foto lokalnya akan dihapus permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: Colors.red.shade600,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.historyDb.deleteRecord(record);
      await _loadRecords();
      widget.onHistoryMutated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _filtered;

    final followUpCount = _countFor(HistoryFilter.followUp);
    final offlineCount = _countFor(HistoryFilter.offline);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Scan'),
      ),
      body: Column(
        children: [
          // Search & Filter (horizontal scroll agar bebas overflow di segala ukuran huruf)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: 'Cari nama penyakit atau catatan blok...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _FilterChip(
                  label: 'Semua (${_records.length})',
                  selected: _filter == HistoryFilter.all,
                  onSelected: () => setState(() => _filter = HistoryFilter.all),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'Berat (${_countFor(HistoryFilter.severe)})',
                  selected: _filter == HistoryFilter.severe,
                  onSelected: () =>
                      setState(() => _filter = HistoryFilter.severe),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'Sedang (${_countFor(HistoryFilter.moderate)})',
                  selected: _filter == HistoryFilter.moderate,
                  onSelected: () =>
                      setState(() => _filter = HistoryFilter.moderate),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'Ringan (${_countFor(HistoryFilter.mild)})',
                  selected: _filter == HistoryFilter.mild,
                  onSelected: () =>
                      setState(() => _filter = HistoryFilter.mild),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'Sehat (${_countFor(HistoryFilter.healthy)})',
                  selected: _filter == HistoryFilter.healthy,
                  onSelected: () =>
                      setState(() => _filter = HistoryFilter.healthy),
                ),
                if (followUpCount > 0) ...[
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Cek Ulang ($followUpCount)',
                    selected: _filter == HistoryFilter.followUp,
                    onSelected: () =>
                        setState(() => _filter = HistoryFilter.followUp),
                  ),
                ],
                if (offlineCount > 0) ...[
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Perlu Online ($offlineCount)',
                    selected: _filter == HistoryFilter.offline,
                    onSelected: () =>
                        setState(() => _filter = HistoryFilter.offline),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 6),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? _buildEmptyState(theme)
                    : RefreshIndicator(
                        onRefresh: _loadRecords,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final rec = items[index];
                            final group = DateFormatter.groupLabel(rec.createdAt);
                            final prevGroup = index > 0
                                ? DateFormatter.groupLabel(
                                    items[index - 1].createdAt,
                                  )
                                : null;
                            final showHeader = group != prevGroup;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (showHeader)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: index == 0 ? 4 : 14,
                                      bottom: 8,
                                    ),
                                    child: Text(
                                      group,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                        color: theme
                                            .colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _HistoryRecordCard(
                                    record: rec,
                                    onTap: () => _openRecord(rec),
                                    onDelete: () => _confirmDelete(rec),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    final isTrulyEmpty = _records.isEmpty;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 16, 32, 84),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.history_toggle_off_rounded,
              size: 58,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              isTrulyEmpty
                  ? 'Belum Ada Riwayat Scan'
                  : 'Tidak Ada Data yang Cocok',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isTrulyEmpty
                  ? 'Setiap daun yang Anda pindai akan tersimpan otomatis di HP ini agar perkembangan kebun mudah dipantau.'
                  : 'Coba ubah filter keparahan atau kata kunci pencarian Anda.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            if (isTrulyEmpty && widget.onStartScan != null) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: widget.onStartScan,
                icon: const Icon(Icons.camera_alt_rounded),
                label: const Text('Pindai Daun Pertama'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(220, 48),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}

class _HistoryRecordCard extends StatelessWidget {
  final ScanRecord record;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _HistoryRecordCard({
    required this.record,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thumbPath = record.overlayImagePath.isNotEmpty
        ? record.overlayImagePath
        : record.originalImagePath;
    final thumbFile = File(thumbPath);

    final needsOnline =
        !record.isHealthy && record.isBananaLeaf && record.isOfflineFallback;
    final hasProgress =
        record.completedSteps.isNotEmpty && record.solutions.isNotEmpty;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 76,
                  height: 76,
                  child: thumbFile.existsSync()
                      ? Image.file(thumbFile, fit: BoxFit.cover)
                      : Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.eco_rounded),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SeverityBadge(severity: record.severity, compact: true),
                        if (needsOnline)
                          _MiniTag(
                            icon: Icons.cloud_sync_rounded,
                            label: 'Perlu Online',
                            bgColor: AppColors.infoSurface(context),
                            fgColor: AppColors.infoOnSurface(context),
                          ),
                        if (record.followUpDate != null)
                          _MiniTag(
                            icon: Icons.event_rounded,
                            label:
                                'Cek ${DateFormatter.formatDateOnly(record.followUpDate!)}',
                            bgColor: record.isFollowUpDue
                                ? AppColors.warningSurface(context)
                                : theme.colorScheme.surfaceContainerHighest,
                            fgColor: record.isFollowUpDue
                                ? AppColors.warningOnSurface(context)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        if (hasProgress)
                          _MiniTag(
                            icon: Icons.checklist_rounded,
                            label:
                                '${record.completedSteps.length}/${record.solutions.length} langkah',
                            bgColor: record.isTreatmentComplete
                                ? AppColors.successSurface(context)
                                : theme.colorScheme.surfaceContainerHighest,
                            fgColor: record.isTreatmentComplete
                                ? AppColors.successOnSurface(context)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.diseaseName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${DateFormatter.formatShort(record.createdAt)} · Bercak ${record.infectedAreaPercentage.toStringAsFixed(1)}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (record.farmerNote.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              record.farmerNote,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              // Target sentuh >= 48x48 dp agar nyaman di lapangan & tidak salah pencet
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 22),
                  tooltip: 'Hapus riwayat',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;

  const _MiniTag({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fgColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }
}
