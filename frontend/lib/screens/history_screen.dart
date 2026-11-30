import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/utils/date_formatter.dart';
import '../models/scan_record.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/history_database_service.dart';
import '../widgets/severity_badge.dart';
import 'result_screen.dart';

enum HistoryFilter { all, diseased, healthy }

/// Layar Riwayat Scan Lokal (SQLite) untuk memantau kondisi kebun dari waktu ke waktu.
class HistoryScreen extends StatefulWidget {
  final String userId;
  final HistoryDatabaseService historyDb;
  final AiDiagnosisService aiService;
  final int refreshToken;
  final VoidCallback onHistoryMutated;
  final VoidCallback onOpenSettings;

  const HistoryScreen({
    super.key,
    required this.userId,
    required this.historyDb,
    required this.aiService,
    required this.refreshToken,
    required this.onHistoryMutated,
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
    _loadRecords();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadRecords();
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
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  List<ScanRecord> get _filtered {
    return _records.where((r) {
      if (_filter == HistoryFilter.diseased && r.isHealthy) return false;
      if (_filter == HistoryFilter.healthy && !r.isHealthy) return false;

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
          const SnackBar(content: Text('File foto asli tidak ditemukan di perangkat.')),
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
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResultScreen.fromRecord(
          record: record,
          originalBytes: origBytes,
          overlayBytes: overlayBytes,
          aiService: widget.aiService,
          historyDb: widget.historyDb,
          onOpenSettings: widget.onOpenSettings,
        ),
      ),
    );
    await _loadRecords();
    widget.onHistoryMutated();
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
              minimumSize: const Size(0, 42),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Scan'),
      ),
      body: Column(
        children: [
          // Search & Filter
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              children: [
                TextField(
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    _FilterChip(
                      label: 'Semua (${_records.length})',
                      selected: _filter == HistoryFilter.all,
                      onSelected: () =>
                          setState(() => _filter = HistoryFilter.all),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Sakit',
                      selected: _filter == HistoryFilter.diseased,
                      onSelected: () =>
                          setState(() => _filter = HistoryFilter.diseased),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Sehat',
                      selected: _filter == HistoryFilter.healthy,
                      onSelected: () =>
                          setState(() => _filter = HistoryFilter.healthy),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? _buildEmptyState(theme)
                    : RefreshIndicator(
                        onRefresh: _loadRecords,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final rec = items[index];
                            return _HistoryRecordCard(
                              record: rec,
                              onTap: () => _openRecord(rec),
                              onDelete: () => _confirmDelete(rec),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.history_toggle_off_rounded,
              size: 64,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 14),
            Text(
              _records.isEmpty
                  ? 'Belum Ada Riwayat Scan'
                  : 'Tidak Ada Data yang Cocok',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _records.isEmpty
                  ? 'Setiap daun yang Anda pindai akan tersimpan otomatis di HP ini agar mudah dipantau.'
                  : 'Coba ubah filter atau kata kunci pencarian Anda.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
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

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 74,
                  height: 74,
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
                    Row(
                      children: [
                        SeverityBadge(severity: record.severity, compact: true),
                        const Spacer(),
                        IconButton(
                          onPressed: onDelete,
                          icon: const Icon(Icons.delete_outline_rounded, size: 19),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: 'Hapus',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.diseaseName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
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
                            size: 13,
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
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
