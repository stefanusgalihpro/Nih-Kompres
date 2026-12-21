import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';

/// Kelompok alat di Beranda, disusun menurut tujuan pengguna.
enum ToolGroup {
  berkas('Siapkan Berkas Daftar'),
  scan('Scan & Teks'),
  foto('Foto'),
  pdf('PDF');

  final String label;
  const ToolGroup(this.label);
}

/// Semua alat di Beranda: satu sumber untuk grup, pencarian, dan shortcut.
enum HomeTool {
  portal('Berkas Pendaftaran', 'Untuk CPNS, BPJS, dan lamaran',
      Icons.assignment_turned_in_outlined, ToolGroup.berkas, 'cpns prakerja lamaran kerja portal unggah upload daftar'),
  ktp('Gabung KTP', 'Depan & belakang dalam 1 halaman', Icons.badge_outlined, ToolGroup.berkas,
      'ktp kk identitas depan belakang bolak balik'),
  stamp('Tandai KTP', 'Cegah salinan disalahgunakan', Icons.verified_user_outlined, ToolGroup.berkas,
      'watermark tanda air pinjol aman ktp dokumen'),
  pasFotoBg('Latar Pas Foto', 'Ganti jadi merah, biru, atau putih', Icons.portrait_outlined, ToolGroup.berkas,
      'pas foto background latar merah biru putih 3x4 4x6'),
  scan(AppStrings.scanDocumentTitle, AppStrings.scanDocumentDesc, Icons.document_scanner_outlined, ToolGroup.scan,
      'kamera scanner camscanner kertas foto dokumen'),
  ocr('Salin Teks', 'Ambil tulisan dari foto atau PDF', Icons.text_snippet_outlined, ToolGroup.scan,
      'ocr teks tulisan copy salin baca'),
  cleanMark('Hapus Tanda Scan', 'Buang tulisan CamScanner', Icons.auto_fix_high_outlined, ToolGroup.scan,
      'camscanner watermark tanda hapus'),
  compressImage(AppStrings.compressImageTitle, AppStrings.compressImageDesc, Icons.photo_size_select_small_rounded,
      ToolGroup.foto, 'kecilkan perkecil ukuran kb mb foto gambar jpg png kompres'),
  convert(AppStrings.convertImageTitle, AppStrings.convertImageDesc, Icons.swap_horiz_rounded, ToolGroup.foto,
      'jpg png webp heic format ubah konversi'),
  crop(AppStrings.cropRotateTitle, AppStrings.cropRotateDesc, Icons.crop_rotate_rounded, ToolGroup.foto,
      'crop potong putar rotasi rasio'),
  exif(AppStrings.exifCleanerTitle, AppStrings.exifCleanerDesc, Icons.privacy_tip_outlined, ToolGroup.foto,
      'exif lokasi gps privasi metadata'),
  viewPdf('Lihat PDF', 'Baca PDF di dalam aplikasi', Icons.chrome_reader_mode_outlined, ToolGroup.pdf,
      'lihat baca buka viewer pdf'),
  compressPdf(AppStrings.compressPdfTitle, AppStrings.compressPdfDesc, Icons.picture_as_pdf_rounded, ToolGroup.pdf,
      'kecilkan perkecil ukuran kb mb pdf kompres'),
  imageToPdf(AppStrings.imageToPdfTitle, AppStrings.imageToPdfDesc, Icons.collections_bookmark_outlined, ToolGroup.pdf,
      'foto gambar jpg jadi pdf'),
  merge(AppStrings.mergePdfTitle, AppStrings.mergePdfDesc, Icons.call_merge_rounded, ToolGroup.pdf,
      'gabung satukan merge pdf'),
  split(AppStrings.splitPdfTitle, AppStrings.splitPdfDesc, Icons.content_cut_rounded, ToolGroup.pdf,
      'pisah split ambil halaman pdf'),
  pdfToImage('PDF ke Gambar', 'Tiap halaman jadi JPG', Icons.image_outlined, ToolGroup.pdf,
      'pdf jadi foto gambar jpg'),
  organize('Atur Halaman PDF', 'Urutkan, putar, beri nomor', Icons.view_agenda_outlined, ToolGroup.pdf,
      'urutkan putar hapus nomor halaman pdf'),
  sign('Tanda Tangan PDF', 'Tempel tanda tangan di PDF', Icons.draw_outlined, ToolGroup.pdf,
      'ttd tanda tangan paraf sign pdf'),
  password('Kunci PDF', 'Pasang atau buka password', Icons.lock_outline_rounded, ToolGroup.pdf,
      'password sandi kunci buka pdf');

  final String title;
  final String description;
  final IconData icon;
  final ToolGroup group;
  final String keywords;
  const HomeTool(this.title, this.description, this.icon, this.group, this.keywords);

  String get cardTitle => title;

  /// Cocok dengan kata kunci pencarian (semua kata harus ada).
  bool matches(String query) {
    final hay = '${title.toLowerCase()} ${description.toLowerCase()} $keywords';
    return query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(hay.contains);
  }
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
