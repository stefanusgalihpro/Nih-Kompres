import '../../../core/l10n/app_lang.dart';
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
    await FileSharingService.shareFiles([file.path], text: context.tr('QRIS ORCA, traktir cimol kentang buat Nih Kompress 🥔', 'ORCA QRIS, buy Nih Kompress a snack 🥔'));
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary(context);
    final sub = AppColors.textSub(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: CustomAppBar(title: context.tr('Traktir Cimol Kentang', 'Buy Us a Snack')),
      body: ListView(
        padding: const EdgeInsets.all(AppDimensions.spaceL),
        children: [
          Text(
            context.tr('Nih Kompress gratis selamanya, tanpa iklan. Kalau aplikasi ini pernah nyelametin kamu dari "ukuran file terlalu besar", boleh traktir cimol kentang seikhlasnya 🥔', 'Nih Kompress is free forever, with no ads. If it ever saved you from "file too large", you are welcome to buy us a snack 🥔'),
            style: AppTextStyles.body.copyWith(color: text, height: 1.5),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Text(
            context.tr('Nggak traktir juga nggak apa-apa, semua fitur tetap jalan.', 'No pressure. Every feature works either way.'),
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
            context.tr('QRIS atas nama ORCA. Bisa dibayar dari GoPay, OVO, DANA, ShopeePay, atau m-banking mana pun.', 'QRIS in the name of ORCA. Pay with GoPay, OVO, DANA, ShopeePay, or any mobile banking app.'),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: sub),
          ),
          const SizedBox(height: AppDimensions.spaceL),
          FilledButton.icon(
            onPressed: () => _saveQr(context),
            icon: const Icon(Icons.download_rounded),
            label: Text(context.tr('Simpan / bagikan QR', 'Save / share QR')),
          ),
          const SizedBox(height: AppDimensions.spaceS),
          Text(
            context.tr('Simpan ke galeri, lalu buka aplikasi bayar kamu dan pilih "scan dari galeri".', 'Save it to your gallery, then open your payment app and choose "scan from gallery".'),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: sub),
          ),
        ],
      ),
    );
  }
}
