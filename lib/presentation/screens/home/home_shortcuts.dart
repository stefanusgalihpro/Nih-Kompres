import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';

/// Semua alat yang bisa dijadikan shortcut di Beranda.
enum HomeTool {
  compressImage(AppStrings.compressImageTitle, AppStrings.compressImageDesc, Icons.photo_size_select_small_rounded),
  compressPdf(AppStrings.compressPdfTitle, AppStrings.compressPdfDesc, Icons.picture_as_pdf_rounded),
  portal('Berkas Portal', 'CPNS, Prakerja, lamaran', Icons.assignment_turned_in_outlined),
  scan(AppStrings.scanDocumentTitle, AppStrings.scanDocumentDesc, Icons.document_scanner_outlined),
  convert(AppStrings.convertImageTitle, AppStrings.convertImageDesc, Icons.transform_rounded),
  crop(AppStrings.cropRotateTitle, AppStrings.cropRotateDesc, Icons.crop_rotate_rounded),
  exif(AppStrings.exifCleanerTitle, AppStrings.exifCleanerDesc, Icons.privacy_tip_outlined),
  ktp('KTP Depan-Belakang', 'Satu halaman siap unggah', Icons.badge_outlined),
  imageToPdf(AppStrings.imageToPdfTitle, AppStrings.imageToPdfDesc, Icons.collections_bookmark_outlined),
  merge(AppStrings.mergePdfTitle, AppStrings.mergePdfDesc, Icons.call_merge_rounded),
  split(AppStrings.splitPdfTitle, AppStrings.splitPdfDesc, Icons.content_cut_rounded),
  pdfToImage('PDF ke Gambar', 'Tiap halaman jadi JPG', Icons.image_outlined),
  stamp('Tandai KTP', 'Aman dari pinjol & penyalahgunaan', Icons.verified_user_outlined),
  cleanMark('Hapus Tanda Scan', 'Buang tulisan CamScanner', Icons.auto_fix_high_outlined),
  sign('Tanda Tangan PDF', 'Gambar atau foto tanda tangan', Icons.draw_outlined),
  password('Password PDF', 'Kunci atau buka password', Icons.lock_outline_rounded),
  organize('Atur Halaman PDF', 'Putar, hapus, urutkan, nomori', Icons.view_agenda_outlined),
  ocr('Salin Teks', 'Ambil tulisan dari foto/PDF', Icons.text_snippet_outlined),
  pasFotoBg('Latar Pas Foto', 'Merah, biru, atau putih', Icons.portrait_outlined);

  final String title;
  final String description;
  final IconData icon;
  const HomeTool(this.title, this.description, this.icon);

  /// Judul pendek untuk kartu besar (satu baris).
  String get cardTitle => this == HomeTool.ktp ? 'KTP Bolak-balik' : title;
}

const kMaxShortcuts = 4;
const kDefaultShortcuts = [HomeTool.compressImage, HomeTool.compressPdf];
const _kKey = 'home_shortcuts';

/// Urutan shortcut pilihan pengguna, disimpan di HP.
class HomeShortcutsNotifier extends StateNotifier<List<HomeTool>> {
  HomeShortcutsNotifier() : super(kDefaultShortcuts) {
    _load();
  }

  static List<HomeTool> parse(List<String>? names) {
    if (names == null) return kDefaultShortcuts;
    final byName = {for (final t in HomeTool.values) t.name: t};
    final list = <HomeTool>[];
    for (final n in names) {
      final t = byName[n];
      if (t != null && !list.contains(t)) list.add(t);
    }
    if (list.isEmpty) return kDefaultShortcuts;
    return list.take(kMaxShortcuts).toList();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    state = parse(prefs.getStringList(_kKey));
  }

  Future<void> set(List<HomeTool> tools) async {
    state = parse([for (final t in tools) t.name]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kKey, [for (final t in state) t.name]);
  }
}

final homeShortcutsProvider =
    StateNotifierProvider<HomeShortcutsNotifier, List<HomeTool>>((ref) => HomeShortcutsNotifier());

/// Lembar "Atur shortcut": centang maks. 4, geser untuk mengurutkan.
class ShortcutEditorSheet extends ConsumerStatefulWidget {
  const ShortcutEditorSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: AppColors.card(context),
        builder: (_) => const ShortcutEditorSheet(),
      );

  @override
  ConsumerState<ShortcutEditorSheet> createState() => _ShortcutEditorSheetState();
}

class _ShortcutEditorSheetState extends ConsumerState<ShortcutEditorSheet> {
  late List<HomeTool> _order;
  late Set<HomeTool> _picked;

  @override
  void initState() {
    super.initState();
    final current = ref.read(homeShortcutsProvider);
    _picked = current.toSet();
    _order = [...current, ...HomeTool.values.where((t) => !current.contains(t))];
  }

  void _toggle(HomeTool t) {
    setState(() {
      if (_picked.contains(t)) {
        if (_picked.length > 1) _picked.remove(t);
      } else if (_picked.length < kMaxShortcuts) {
        _picked.add(t);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maksimal $kMaxShortcuts shortcut. Hapus centang salah satu dulu.')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Atur shortcut', style: AppTextStyles.headline.copyWith(fontSize: 18, color: text)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Centang maksimal $kMaxShortcuts alat (${_picked.length}/$kMaxShortcuts). Tahan dan geser untuk ganti urutan.',
                style: AppTextStyles.bodySmall.copyWith(color: sub),
              ),
            ),
            Expanded(
              child: ReorderableListView(
                buildDefaultDragHandles: false,
                onReorder: (from, to) => setState(() {
                  if (to > from) to--;
                  _order.insert(to, _order.removeAt(from));
                }),
                children: [
                  for (var i = 0; i < _order.length; i++)
                    ListTile(
                      key: ValueKey(_order[i]),
                      onTap: () => _toggle(_order[i]),
                      leading: Checkbox(value: _picked.contains(_order[i]), onChanged: (_) => _toggle(_order[i])),
                      title: Text(_order[i].title, style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: Icon(Icons.drag_handle_rounded, color: sub),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      _picked = kDefaultShortcuts.toSet();
                      _order = [...kDefaultShortcuts, ...HomeTool.values.where((t) => !kDefaultShortcuts.contains(t))];
                    }),
                    child: const Text('Kembalikan bawaan'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      ref.read(homeShortcutsProvider.notifier).set(_order.where(_picked.contains).toList());
                      Navigator.of(context).pop();
                    },
                    child: const Text('Simpan'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
