import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../data/offline_disease_catalog.dart';
import '../models/disease_info.dart';
import '../widgets/disease_visual_illustration.dart';

enum _CatalogFilter { all, leafSpot, wiltYellowing, highRisk, healthy }

/// Menu Katalog Penyakit Daun Pisang Offline dengan ilustrasi pola gejala visual
/// dan filter berbasis gejala agar mudah dikenali petani di kebun.
class CatalogScreen extends StatefulWidget {
  final VoidCallback? onStartScan;

  const CatalogScreen({super.key, this.onStartScan});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _CatalogFilter _filter = _CatalogFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<DiseaseInfo> get _filtered {
    final lower = _query.toLowerCase();
    return offlineDiseaseCatalog.where((d) {
      final matchesFilter = switch (_filter) {
        _CatalogFilter.all => true,
        _CatalogFilter.leafSpot => d.category == DiseaseSymptomCategory.leafSpot,
        _CatalogFilter.wiltYellowing =>
          d.category == DiseaseSymptomCategory.wiltYellowing,
        _CatalogFilter.highRisk => d.isHighRisk,
        _CatalogFilter.healthy => d.category == DiseaseSymptomCategory.healthy,
      };
      if (!matchesFilter) return false;

      if (lower.isEmpty) return true;
      return d.name.toLowerCase().contains(lower) ||
          d.scientificName.toLowerCase().contains(lower) ||
          d.summary.toLowerCase().contains(lower) ||
          d.visualCueCaption.toLowerCase().contains(lower) ||
          d.pathogenType.toLowerCase().contains(lower);
    }).toList();
  }

  void _openDetail(DiseaseInfo info) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.88,
        minChildSize: 0.5,
        maxChildSize: 0.96,
        expand: false,
        builder: (context, scrollController) {
          return _DiseaseDetailSheet(
            info: info,
            scrollController: scrollController,
            onStartScan: widget.onStartScan == null
                ? null
                : () {
                    Navigator.of(sheetContext).pop();
                    widget.onStartScan?.call();
                  },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Katalog Penyakit'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: Icon(
                Icons.offline_pin_rounded,
                size: 17,
                color: AppColors.successOnSurface(context),
              ),
              label: Text(
                'Offline',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.successOnSurface(context),
                ),
              ),
              color: WidgetStatePropertyAll(AppColors.successSurface(context)),
              backgroundColor: AppColors.successSurface(context),
              side: BorderSide(
                color: AppColors.successOnSurface(context).withValues(alpha: 0.35),
              ),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: 'Cari gejala atau nama penyakit (Sigatoka, Layu...)',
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

          // Filter cepat berdasarkan gejala visual (mudah dipakai tanpa tahu nama ilmiah)
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: _filter == _CatalogFilter.all,
                  onSelected: (_) =>
                      setState(() => _filter = _CatalogFilter.all),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Bercak Daun'),
                  selected: _filter == _CatalogFilter.leafSpot,
                  onSelected: (_) =>
                      setState(() => _filter = _CatalogFilter.leafSpot),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Layu & Kuning'),
                  selected: _filter == _CatalogFilter.wiltYellowing,
                  onSelected: (_) =>
                      setState(() => _filter = _CatalogFilter.wiltYellowing),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Risiko Tinggi'),
                  selected: _filter == _CatalogFilter.highRisk,
                  onSelected: (_) =>
                      setState(() => _filter = _CatalogFilter.highRisk),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Daun Sehat'),
                  selected: _filter == _CatalogFilter.healthy,
                  onSelected: (_) =>
                      setState(() => _filter = _CatalogFilter.healthy),
                ),
              ],
            ),
          ),

          const SizedBox(height: 6),

          Expanded(
            child: items.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 88),
                      child: Text(
                        'Tidak ada penyakit yang cocok dengan "$_query".',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final accent = AppColors.adaptiveStatusColor(
                        context,
                        item.accentColor,
                      );
                      final badgeBg = AppColors.adaptiveStatusBg(
                        context,
                        item.accentColor.withValues(alpha: 0.12),
                        item.accentColor,
                      );

                      return Card(
                        child: InkWell(
                          onTap: () => _openDetail(item),
                          borderRadius: BorderRadius.circular(18),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Ilustrasi pola gejala visual (atau foto aset jika tersedia)
                                DiseaseVisualIllustration(
                                  disease: item,
                                  width: 76,
                                  height: 76,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: badgeBg,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              'Risiko: ${item.riskLevel}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            item.pathogenType,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        item.name,
                                        style:
                                            theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        item.visualCueCaption,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DiseaseDetailSheet extends StatelessWidget {
  final DiseaseInfo info;
  final ScrollController scrollController;
  final VoidCallback? onStartScan;

  const _DiseaseDetailSheet({
    required this.info,
    required this.scrollController,
    this.onStartScan,
  });

  Future<void> _shareDiseaseGuide() async {
    final buffer = StringBuffer()
      ..writeln('=== PANDUAN PENYAKIT PISANG (LeafScan) ===')
      ..writeln('${info.name} (${info.scientificName})')
      ..writeln('Risiko: ${info.riskLevel} · ${info.pathogenType}')
      ..writeln()
      ..writeln('Ciri Visual: ${info.visualCueCaption}')
      ..writeln()
      ..writeln('Langkah Penanganan:');
    for (int i = 0; i < info.treatments.length; i++) {
      buffer.writeln('${i + 1}. ${info.treatments[i]}');
    }
    await Share.share(buffer.toString().trim(), subject: info.name);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.adaptiveStatusColor(context, info.accentColor);

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        // Banner ilustrasi gejala visual lebar
        DiseaseVisualIllustration(
          disease: info,
          width: double.infinity,
          height: 176,
          borderRadius: BorderRadius.circular(18),
          showCaptionBadge: true,
        ),
        const SizedBox(height: 16),

        Text(
          info.name,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${info.scientificName} · ${info.pathogenType}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontStyle: FontStyle.italic,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          info.summary,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
        ),
        const SizedBox(height: 18),

        // Tindakan cepat: Bagikan ke Grup Tani atau Pindai Daun Sekarang
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _shareDiseaseGuide,
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Bagikan Info'),
              ),
            ),
            if (onStartScan != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onStartScan,
                  icon: const Icon(Icons.camera_alt_rounded, size: 18),
                  label: const Text('Pindai Daun'),
                ),
              ),
            ],
          ],
        ),

        const SizedBox(height: 18),
        _buildSection(
          context,
          title: 'Langkah Penanganan',
          icon: Icons.healing_rounded,
          color: AppColors.adaptiveStatusColor(context, AppColors.primary),
          items: info.treatments,
          numbered: true,
        ),
        const SizedBox(height: 14),
        _buildSection(
          context,
          title: 'Gejala Utama di Daun',
          icon: Icons.visibility_rounded,
          color: accent,
          items: info.symptoms,
        ),
        const SizedBox(height: 14),
        _buildSection(
          context,
          title: 'Penyebab & Penularan',
          icon: Icons.biotech_rounded,
          color: theme.colorScheme.onSurfaceVariant,
          items: info.causes,
        ),
        const SizedBox(height: 14),
        _buildSection(
          context,
          title: 'Pencegahan',
          icon: Icons.shield_outlined,
          color: AppColors.adaptiveStatusColor(context, const Color(0xFF0D9488)),
          items: info.prevention,
        ),
      ],
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required List<String> items,
    bool numbered = false,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...items.asMap().entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      numbered ? '${entry.key + 1}. ' : '• ',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        entry.value,
                        style:
                            theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
