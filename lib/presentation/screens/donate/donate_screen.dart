import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_dimensions.dart';
import '../../../core/theme/text_styles.dart';
import '../../../services/storage/file_sharing_service.dart';
import '../../shared_widgets/custom_app_bar.dart';
import '../../shared_widgets/rounded_card.dart';

/// Donasi sukarela. Tanpa pengingat, tanpa fitur terkunci, tanpa data.
class DonateScreen extends StatelessWidget {
  const DonateScreen({super.key});

  static const qrAsset = 'assets/donate/qris_orca.png';

  Future<void> _saveQr(BuildContext context) async {
    final data = await rootBundle.load(qrAsset);
    final file = File('${(await getTemporaryDirectory()).path}/QRIS_ORCA_NihKompress.png');
    await file.writeAsBytes(data.buffer.asUint8List());
    await FileSharingService.shareFiles([file.path], text: 'QRIS ORCA, traktir cimol kentang buat Nih Kompress 🥔');
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: const CustomAppBar(title: 'Traktir Cimol Kentang'),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            'Nih Kompress gratis selamanya, tanpa iklan. Kalau aplikasi ini pernah '
            'nyelametin kamu dari "ukuran file terlalu besar", boleh traktir cimol '
            'kentang seikhlasnya 🥔',
            style: AppTextStyles.body.copyWith(color: text, height: 1.5),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Text(
            'Nggak traktir juga nggak apa-apa, semua fitur tetap jalan.',
            style: AppTextStyles.bodySmall.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          RoundedCard(
            padding: const EdgeInsets.all(AppDimensions.spaceS),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(qrAsset, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Text(
            'QRIS atas nama ORCA. Bisa dibayar dari GoPay, OVO, DANA, ShopeePay, '
            'atau m-banking mana pun.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          FilledButton.icon(
            onPressed: () => _saveQr(context),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Simpan / bagikan QR'),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Text(
            'Simpan ke galeri, lalu buka aplikasi bayar kamu dan pilih "scan dari galeri".',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: sub),
          ),
        ],
      ),
    );
  }
}
