import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/l10n/app_lang.dart';
import '../../../core/theme/text_styles.dart';

/// Kategori alat di Beranda, disusun menurut tujuan pengguna.
enum ToolGroup {
  berkas('Berkas & Identitas', 'Documents & ID', Icons.badge_outlined),
  scan('Scan & Teks', 'Scan & Text', Icons.document_scanner_outlined),
  foto('Foto', 'Photos', Icons.photo_library_outlined),
  pdf('PDF', 'PDF', Icons.picture_as_pdf_outlined);

  final String label;
  final String labelEn;
  final IconData icon;
  const ToolGroup(this.label, this.labelEn, this.icon);

  String labelOf(BuildContext c) => c.tr(label, labelEn);
  List<HomeTool> get tools => [for (final t in HomeTool.values) if (t.group == this) t];
}

/// Semua alat: satu sumber untuk kategori, pencarian, dan shortcut.
/// Deskripsi ditulis sebagai satu frasa kerja yang ringkas.
enum HomeTool {
  portal('Berkas Pendaftaran', 'Sesuaikan berkas dengan syarat CPNS, BPJS, dan lamaran', 'Application Files',
      'Match files to CPNS, BPJS, and job portal rules', Icons.assignment_turned_in_outlined, ToolGroup.berkas,
      'cpns prakerja lamaran kerja portal unggah upload daftar job'),
  ktp('Gabung KTP', 'Satukan sisi depan dan belakang dalam satu halaman', 'Combine ID Card',
      'Put front and back on one page', Icons.badge_outlined, ToolGroup.berkas,
      'ktp kk identitas depan belakang bolak balik id card'),
  stamp('Tandai KTP', 'Tambahkan tanda air pada salinan identitas', 'Watermark ID', 'Add a watermark to ID copies',
      Icons.verified_user_outlined, ToolGroup.berkas, 'watermark tanda air pinjol aman ktp dokumen'),
  pasFotoBg('Latar Pas Foto', 'Ganti latar menjadi merah, biru, atau putih', 'Photo Background',
      'Change the background to red, blue, or white', Icons.portrait_outlined, ToolGroup.berkas,
      'pas foto background latar merah biru putih 3x4 4x6 passport'),
  scan(AppStrings.scanDocumentTitle, AppStrings.scanDocumentDesc, 'Scan Document', 'Turn paper into a clean PDF',
      Icons.document_scanner_outlined, ToolGroup.scan, 'kamera scanner camscanner kertas foto dokumen camera'),
  ocr('Salin Teks', 'Ambil teks dari foto atau PDF', 'Extract Text', 'Copy text from a photo or PDF',
      Icons.text_snippet_outlined, ToolGroup.scan, 'ocr teks tulisan copy salin baca'),
  cleanMark('Hapus Tanda Scan', 'Hapus tanda air dari aplikasi pemindai', 'Remove Scan Mark',
      'Remove scanner app watermarks', Icons.auto_fix_high_outlined, ToolGroup.scan, 'camscanner watermark tanda hapus'),
  compressImage(AppStrings.compressImageTitle, AppStrings.compressImageDesc, 'Compress Photo', 'Reduce photo file size',
      Icons.photo_size_select_small_rounded, ToolGroup.foto, 'kecilkan perkecil ukuran kb mb foto gambar jpg png kompres image'),
  convert(AppStrings.convertImageTitle, AppStrings.convertImageDesc, 'Convert Photo', 'Convert to JPG, PNG, or WebP',
      Icons.swap_horiz_rounded, ToolGroup.foto, 'jpg png webp heic format ubah konversi'),
  crop(AppStrings.cropRotateTitle, AppStrings.cropRotateDesc, 'Crop & Rotate', 'Adjust framing and orientation',
      Icons.crop_rotate_rounded, ToolGroup.foto, 'crop potong putar rotasi rasio'),
  exif(AppStrings.exifCleanerTitle, AppStrings.exifCleanerDesc, 'Remove Photo Info', 'Strip location and camera data',
      Icons.privacy_tip_outlined, ToolGroup.foto, 'exif lokasi gps privasi metadata'),
  viewPdf('Lihat PDF', 'Buka dan baca PDF', 'View PDF', 'Open and read PDF files', Icons.chrome_reader_mode_outlined,
      ToolGroup.pdf, 'lihat baca buka viewer pdf'),
  compressPdf(AppStrings.compressPdfTitle, AppStrings.compressPdfDesc, 'Compress PDF', 'Reduce PDF file size',
      Icons.picture_as_pdf_rounded, ToolGroup.pdf, 'kecilkan perkecil ukuran kb mb pdf kompres'),
  imageToPdf(AppStrings.imageToPdfTitle, AppStrings.imageToPdfDesc, 'Photo to PDF', 'Combine photos into one PDF',
      Icons.collections_bookmark_outlined, ToolGroup.pdf, 'foto gambar jpg jadi pdf image'),
  merge(AppStrings.mergePdfTitle, AppStrings.mergePdfDesc, 'Merge PDF', 'Combine several PDF files',
      Icons.call_merge_rounded, ToolGroup.pdf, 'gabung satukan merge pdf'),
  split(AppStrings.splitPdfTitle, AppStrings.splitPdfDesc, 'Split PDF', 'Extract selected pages',
      Icons.content_cut_rounded, ToolGroup.pdf, 'pisah split ambil halaman pdf'),
  wordToPdf('Word ke PDF', 'Ubah dokumen Word menjadi PDF', 'Word to PDF', 'Convert a Word document to PDF',
      Icons.description_outlined, ToolGroup.pdf, 'word docx doc dokumen jadi pdf ubah konversi'),
  pdfToImage('PDF ke Foto', 'Ubah tiap halaman menjadi foto JPG', 'PDF to Photo', 'Export each page as a JPG photo',
      Icons.image_outlined, ToolGroup.pdf, 'pdf jadi foto gambar jpg'),
  organize('Atur Halaman PDF', 'Urutkan, putar, dan beri nomor halaman', 'Organize PDF',
      'Reorder, rotate, and number pages', Icons.view_agenda_outlined, ToolGroup.pdf,
      'urutkan putar hapus nomor halaman pdf'),
  sign('Tanda Tangan PDF', 'Bubuhkan tanda tangan pada PDF', 'Sign PDF', 'Add your signature to a PDF',
      Icons.draw_outlined, ToolGroup.pdf, 'ttd tanda tangan paraf sign pdf'),
  password('Kunci PDF', 'Pasang atau lepas kata sandi', 'Protect PDF', 'Add or remove a password',
      Icons.lock_outline_rounded, ToolGroup.pdf, 'password sandi kunci buka pdf');

  final String title;
  final String description;
  final String titleEn;
  final String descriptionEn;
  final IconData icon;
  final ToolGroup group;
  final String keywords;
  const HomeTool(this.title, this.description, this.titleEn, this.descriptionEn, this.icon, this.group, this.keywords);

  String get cardTitle => title;
  String titleOf(BuildContext c) => c.tr(title, titleEn);
  String descriptionOf(BuildContext c) => c.tr(description, descriptionEn);

  /// Cocok dengan kata kunci pencarian dalam kedua bahasa (semua kata harus ada).
  bool matches(String query) {
    final hay = '$title $description $titleEn $descriptionEn'.toLowerCase() + ' $keywords';
    return query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(hay.contains);
  }
}

const kMaxShortcuts = 6;
const kDefaultShortcuts = [HomeTool.compressImage, HomeTool.compressPdf, HomeTool.scan, HomeTool.portal];
// Bawaan versi lama; pengguna yang belum pernah mengubahnya ikut dapat bawaan baru.
const _kOldDefault = ['compressImage', 'compressPdf'];
const _kKey = 'home_shortcuts';

/// Urutan shortcut pilihan pengguna, disimpan di HP.
class HomeShortcutsNotifier extends StateNotifier<List<HomeTool>> {
  HomeShortcutsNotifier() : super(kDefaultShortcuts) {
    _load();
  }

  static List<HomeTool> parse(List<String>? names) {
    if (names == null || (names.length == 2 && names[0] == _kOldDefault[0] && names[1] == _kOldDefault[1])) {
      return kDefaultShortcuts;
    }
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
          SnackBar(content: Text(context.tr('Maksimal $kMaxShortcuts pintasan. Hapus centang salah satu terlebih dahulu.', 'You can pin up to $kMaxShortcuts shortcuts. Unpin one first.'))),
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
              child: Text(context.tr('Atur pintasan', 'Edit shortcuts'), style: AppTextStyles.headline.copyWith(fontSize: 18, color: text)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                context.tr('Pilih hingga $kMaxShortcuts alat (${_picked.length}/$kMaxShortcuts). Tahan dan geser untuk mengubah urutan.', 'Choose up to $kMaxShortcuts tools (${_picked.length}/$kMaxShortcuts). Press and drag to reorder.'),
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
                      title: Text(_order[i].titleOf(context), style: AppTextStyles.title.copyWith(fontSize: 14, color: text)),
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
                    child: Text(context.tr('Kembalikan bawaan', 'Reset')),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      ref.read(homeShortcutsProvider.notifier).set(_order.where(_picked.contains).toList());
                      Navigator.of(context).pop();
                    },
                    child: Text(context.tr('Simpan', 'Save')),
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
