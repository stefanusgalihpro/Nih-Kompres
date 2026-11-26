import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/file_size_formatter.dart';
import '../../../data/models/processed_file_item.dart';
import '../../../data/repositories/history_repository.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final HistoryRepository _repository = HistoryRepository();
  List<ProcessedFileItem> _items = [];
  bool _isLoading = true;
  int _selectedFilterIndex = 0; // 0: Semua, 1: Gambar, 2: PDF

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final items = await _repository.getAllItems();
    setState(() {
      _items = items;
      _isLoading = false;
    });
  }

  List<ProcessedFileItem> get _filteredItems {
    if (_selectedFilterIndex == 1) {
      return _items
          .where((i) =>
              i.fileType == ProcessedFileType.compressedImage ||
              i.fileType == ProcessedFileType.convertedImage)
          .toList();
    } else if (_selectedFilterIndex == 2) {
      return _items
          .where((i) =>
              i.fileType == ProcessedFileType.compressedPdf ||
              i.fileType == ProcessedFileType.imageToPdf ||
              i.fileType == ProcessedFileType.mergedPdf)
          .toList();
    }
    return _items;
  }

  Future<void> _deleteItem(ProcessedFileItem item) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: AppDimensions.roundedLarge),
        title: Text('Hapus Riwayat?', style: AppTextStyles.title),
        content: Text(
          'Hapus "${item.originalName}" dari riwayat pemrosesan?',
          style: AppTextStyles.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus', style: TextStyle(color: AppColors.white)),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      await _repository.removeItem(item.id, deletePhysicalFile: false);
      _loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Item dihapus dari riwayat')),
        );
      }
    }
  }

  Future<void> _clearAllHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: AppDimensions.roundedLarge),
        title: Text('Kosongkan Semua Riwayat?', style: AppTextStyles.title),
        content: const Text(
          'Semua catatan riwayat pemrosesan akan dihapus. Berkas yang sudah kamu simpan tetap aman di HP.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Kosongkan', style: TextStyle(color: AppColors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _repository.clearAll();
      _loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.blushWhite,
      appBar: CustomAppBar(
        title: AppStrings.navHistory,
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined, color: AppColors.deepMauve),
              tooltip: 'Kosongkan Riwayat',
              onPressed: _clearAllHistory,
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.deepMauve))
          : Column(
              children: [
                // Filter Tabs (Semua, Gambar, PDF)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spaceL,
                    vertical: AppDimensions.spaceS,
                  ),
                  child: Row(
                    children: [
                      _buildFilterChip(0, 'Semua (${_items.length})'),
                      const SizedBox(width: AppDimensions.spaceS),
                      _buildFilterChip(
                        1,
                        'Gambar (${_items.where((i) => i.fileType == ProcessedFileType.compressedImage || i.fileType == ProcessedFileType.convertedImage).length})',
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      _buildFilterChip(
                        2,
                        'PDF (${_items.where((i) => i.fileType == ProcessedFileType.compressedPdf || i.fileType == ProcessedFileType.imageToPdf || i.fileType == ProcessedFileType.mergedPdf).length})',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppDimensions.spaceS),

                // Daftar Item Riwayat
                Expanded(
                  child: _filteredItems.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          color: AppColors.deepMauve,
                          onRefresh: _loadHistory,
                          child: ListView.builder(
                            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            padding: const EdgeInsets.fromLTRB(
                              AppDimensions.spaceL,
                              AppDimensions.spaceS,
                              AppDimensions.spaceL,
                              AppDimensions.spaceXL,
                            ),
                            itemCount: _filteredItems.length,
                            itemBuilder: (context, index) {
                              final item = _filteredItems[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: AppDimensions.spaceM),
                                child: _buildHistoryCard(item),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final isSelected = _selectedFilterIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilterIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.spaceS),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.lavender : AppColors.white,
            borderRadius: AppDimensions.roundedSmall,
            border: Border.all(
              color: isSelected ? AppColors.mediumPurple : AppColors.divider,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: AppTextStyles.chip.copyWith(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryCard(ProcessedFileItem item) {
    final isPdf = item.fileType == ProcessedFileType.compressedPdf ||
        item.fileType == ProcessedFileType.imageToPdf ||
        item.fileType == ProcessedFileType.mergedPdf;

    final reduction = FileSizeFormatter.calculateReductionPercentage(
      item.originalBytes,
      item.resultBytes,
    );

    return RoundedCard(
      padding: const EdgeInsets.all(AppDimensions.spaceM),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40.0,
                height: 40.0,
                decoration: BoxDecoration(
                  color: isPdf ? AppColors.softPink : AppColors.lavender,
                  borderRadius: AppDimensions.roundedSmall,
                ),
                child: Icon(
                  isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                  color: AppColors.deepMauve,
                  size: AppDimensions.iconM,
                ),
              ),
              const SizedBox(width: AppDimensions.spaceM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.originalName,
                      style: AppTextStyles.title.copyWith(fontSize: 14.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      DateFormatter.format(item.processedAt),
                      style: AppTextStyles.bodySmall.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (reduction > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.spaceS,
                    vertical: AppDimensions.spaceXS,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.softPink,
                    borderRadius: AppDimensions.roundedSmall,
                  ),
                  child: Text(
                    '-${reduction.toStringAsFixed(0)}%',
                    style: AppTextStyles.badge,
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.more_vert_rounded, size: 20.0),
                color: AppColors.textMuted,
                onPressed: () => _deleteItem(item),
              ),
            ],
          ),
          const SizedBox(height: AppDimensions.spaceM),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.spaceM,
              vertical: AppDimensions.spaceS,
            ),
            decoration: BoxDecoration(
              color: AppColors.blushWhite,
              borderRadius: AppDimensions.roundedSmall,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${FileSizeFormatter.formatBytes(item.originalBytes)}  →  ${FileSizeFormatter.formatBytes(item.resultBytes)}',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.deepMauve,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () => FileSharingService.openFile(item.outputPath),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: Row(
                          children: [
                            const Icon(Icons.visibility_outlined, size: 14.0, color: AppColors.deepMauve),
                            const SizedBox(width: 4.0),
                            Text('Buka', style: AppTextStyles.button.copyWith(fontSize: 12.0)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppDimensions.spaceM),
                    InkWell(
                      onTap: () => FileSharingService.shareFile(item.outputPath),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: Row(
                          children: [
                            const Icon(Icons.share_outlined, size: 14.0, color: AppColors.deepMauve),
                            const SizedBox(width: 4.0),
                            Text('Bagikan', style: AppTextStyles.button.copyWith(fontSize: 12.0)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spaceXL),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80.0,
              height: 80.0,
              decoration: BoxDecoration(
                color: AppColors.lavender.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.history_rounded,
                size: 40.0,
                color: AppColors.deepMauve,
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
            Text(
              AppStrings.historyEmptyTitle,
              style: AppTextStyles.headline.copyWith(fontSize: 17.0),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            Text(
              AppStrings.historyEmptyDesc,
              style: AppTextStyles.subtitle,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
