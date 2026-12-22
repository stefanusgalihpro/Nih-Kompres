import '../../../core/l10n/app_lang.dart';
import 'dart:io';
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
  /// Naik setiap kali tab Riwayat dibuka, supaya daftar dimuat ulang.
  final int refreshToken;

  const HistoryScreen({super.key, this.refreshToken = 0});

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

  @override
  void didUpdateWidget(HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final items = await _repository.getAllItems();
    if (!mounted) return;
    setState(() {
      _items = items;
      _isLoading = false;
    });
  }

  List<ProcessedFileItem> get _filteredItems {
    if (_selectedFilterIndex == 1) {
      return _items.where((i) => !i.isPdf).toList();
    } else if (_selectedFilterIndex == 2) {
      return _items.where((i) => i.isPdf).toList();
    }
    return _items;
  }

  /// Pilihan per file: hapus dari riwayat saja, atau sekalian hapus berkasnya.
  Future<void> _showItemMenu(ProcessedFileItem item) async {
    final fileExists = File(item.outputPath).existsSync();
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.0)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppDimensions.spaceS),
            ListTile(
              title: Text(item.originalName, style: context.text.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ListTile(
              leading: Icon(Icons.playlist_remove_rounded, color: AppColors.textPrimary(context)),
              title: Text(context.tr('Hapus dari riwayat', 'Remove from history'), style: context.text.body),
              subtitle: Text(context.tr('Berkas tetap tersimpan di HP', 'The file stays on your phone'), style: context.text.bodySmall),
              onTap: () => Navigator.of(ctx).pop('history'),
            ),
            if (fileExists)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                title: Text(context.tr('Hapus berkas juga', 'Delete the file too'), style: context.text.body.copyWith(color: AppColors.error)),
                subtitle: Text(context.tr('Berkas hasil dihapus dari HP', 'The result file is deleted from your phone'), style: context.text.bodySmall),
                onTap: () => Navigator.of(ctx).pop('file'),
              ),
            const SizedBox(height: AppDimensions.spaceS),
          ],
        ),
      ),
    );
    if (choice == 'history') {
      await _deleteItem(item);
    } else if (choice == 'file') {
      await _deleteItem(item, deleteFile: true);
    }
  }

  Future<void> _deleteItem(ProcessedFileItem item, {bool deleteFile = false}) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card(context),
        shape: RoundedRectangleBorder(borderRadius: AppDimensions.roundedLarge),
        title: Text(deleteFile ? context.tr('Hapus Berkas?', 'Delete File?') : context.tr('Hapus Riwayat?', 'Remove from History?'), style: context.text.title),
        content: Text(
          deleteFile
              ? context.tr('Berkas hasil "${item.originalName}" akan dihapus dari HP dan tidak bisa dikembalikan.', 'The result file for "${item.originalName}" will be deleted from your phone. This cannot be undone.')
              : context.tr('Hapus "${item.originalName}" dari riwayat? Berkasnya tetap tersimpan.', 'Remove "${item.originalName}" from history? The file stays saved.'),
          style: context.text.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.tr('Batal', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.tr('Hapus', 'Delete'), style: TextStyle(color: AppColors.card(context))),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      await _repository.removeItem(item.id, deletePhysicalFile: deleteFile);
      _loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(deleteFile ? context.tr('Berkas dihapus', 'File deleted') : context.tr('Item dihapus dari riwayat', 'Removed from history'))),
        );
      }
    }
  }

  Future<void> _clearAllHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card(context),
        shape: RoundedRectangleBorder(borderRadius: AppDimensions.roundedLarge),
        title: Text(context.tr('Kosongkan Semua Riwayat?', 'Clear All History?'), style: context.text.title),
        content: Text(
          context.tr('Semua catatan riwayat pemrosesan akan dihapus. Berkas yang sudah kamu simpan tetap aman di HP.', 'All history entries will be removed. Files you saved stay on your phone.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.tr('Batal', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.tr('Kosongkan', 'Clear'), style: TextStyle(color: AppColors.card(context))),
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
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(
        title: AppStrings.navHistory,
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: AppColors.textPrimary(context)),
              tooltip: context.tr('Kosongkan Riwayat', 'Clear History'),
              onPressed: _clearAllHistory,
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: AppColors.textPrimary(context)))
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
                      _buildFilterChip(0, context.tr('Semua (${_items.length})', 'All (${_items.length})')),
                      const SizedBox(width: AppDimensions.spaceS),
                      _buildFilterChip(
                        1,
                        context.tr('Gambar (${_items.where((i) => !i.isPdf).length})', 'Images (${_items.where((i) => !i.isPdf).length})'),
                      ),
                      const SizedBox(width: AppDimensions.spaceS),
                      _buildFilterChip(
                        2,
                        'PDF (${_items.where((i) => i.isPdf).length})',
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
                          color: AppColors.textPrimary(context),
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
            color: isSelected ? AppColors.accentLavender(context) : AppColors.card(context),
            borderRadius: AppDimensions.roundedSmall,
            border: Border.all(
              color: isSelected ? AppColors.mediumPurple : AppColors.divider,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: context.text.chip.copyWith(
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
    final isPdf = item.isPdf;
    final fileExists = File(item.outputPath).existsSync();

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
                  color: isPdf ? AppColors.accentPink(context) : AppColors.accentLavender(context),
                  borderRadius: AppDimensions.roundedSmall,
                ),
                child: Icon(
                  isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                  color: AppColors.textPrimary(context),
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
                      style: context.text.title.copyWith(fontSize: 14.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      DateFormatter.format(item.processedAt),
                      style: context.text.bodySmall.copyWith(fontSize: 11.5),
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
                    color: AppColors.accentPink(context),
                    borderRadius: AppDimensions.roundedSmall,
                  ),
                  child: Text(
                    '-${reduction.toStringAsFixed(0)}%',
                    style: context.text.badge,
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.more_vert_rounded, size: 20.0),
                color: AppColors.textSub(context),
                tooltip: context.tr('Pilihan', 'Options'),
                onPressed: () => _showItemMenu(item),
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
              color: AppColors.bg(context),
              borderRadius: AppDimensions.roundedSmall,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${FileSizeFormatter.formatBytes(item.originalBytes)}  →  ${FileSizeFormatter.formatBytes(item.resultBytes)}',
                  style: context.text.bodySmall.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                if (!fileExists)
                  Text(context.tr('Berkas sudah dihapus', 'File deleted'), style: context.text.bodySmall)
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => FileSharingService.openFile(item.outputPath),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Row(
                            children: [
                              Icon(Icons.visibility_outlined, size: 14.0, color: AppColors.textPrimary(context)),
                              const SizedBox(width: 4.0),
                              Text(context.tr('Buka', 'Open'), style: context.text.button.copyWith(fontSize: 12.0)),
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
                              Icon(Icons.share_outlined, size: 14.0, color: AppColors.textPrimary(context)),
                              const SizedBox(width: 4.0),
                              Text(context.tr('Bagikan', 'Share'), style: context.text.button.copyWith(fontSize: 12.0)),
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
                color: AppColors.accentLavender(context).withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.history_rounded,
                size: 40.0,
                color: AppColors.textPrimary(context),
              ),
            ),
            const SizedBox(height: AppDimensions.spaceL),
            Text(
              context.tr(AppStrings.historyEmptyTitle, 'No History Yet'),
              style: context.text.headline.copyWith(fontSize: 17.0),
            ),
            const SizedBox(height: AppDimensions.spaceS),
            Text(
              context.tr(AppStrings.historyEmptyDesc, 'Files you compress or convert will appear here.'),
              style: context.text.subtitle,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
