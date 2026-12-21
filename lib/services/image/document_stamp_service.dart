import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:image/image.dart' as img;

/// Menambahkan tulisan pengaman miring berulang di atas foto dokumen
/// (KTP, KK, slip gaji) supaya salinannya tidak bisa dipakai untuk hal lain.
abstract final class DocumentStamp {
  static img.Image stamp(img.Image src, String text, {int opacity = 95}) {
    final out = img.Image.from(src).convert(numChannels: 3);
    final label = text.trim().isEmpty ? 'SALINAN' : text.trim();

    // Gambar tulisan di lapisan bening, lalu skalakan sesuai ukuran foto.
    final font = img.arial48;
    var textW = 0;
    for (final c in label.codeUnits) {
      textW += font.characters[c]?.xAdvance ?? 26;
    }
    final tw = textW + 40;
    var layer = img.Image(width: tw, height: 70, numChannels: 4);
    // Bayangan terang tipis supaya tetap terbaca di atas pas foto gelap.
    img.drawString(layer, label, font: font, x: 22, y: 10,
        color: img.ColorRgba8(255, 255, 255, opacity ~/ 2));
    img.drawString(layer, label, font: font, x: 20, y: 8,
        color: img.ColorRgba8(40, 40, 60, opacity));
    final targetW = math.max(src.width, src.height) * 0.55;
    final scale = targetW / tw;
    layer = img.copyResize(layer,
        width: (tw * scale).round(), height: (70 * scale).round(),
        interpolation: img.Interpolation.linear);
    layer = img.copyRotate(layer, angle: -28);

    // Ulangi seperti ubin supaya seluruh dokumen tertutup.
    final stepX = (layer.width * 1.05).round();
    final stepY = (layer.height * 0.75).round().clamp(40, 100000);
    var row = 0;
    for (var y = -layer.height ~/ 2; y < out.height; y += stepY) {
      final offset = row.isOdd ? stepX ~/ 2 : 0;
      for (var x = -layer.width ~/ 2 - offset; x < out.width; x += stepX) {
        img.compositeImage(out, layer, dstX: x, dstY: y);
      }
      row++;
    }
    return out;
  }

  static Future<void> stampFile(String input, String output, String text) {
    return Isolate.run(() {
      final decoded = img.decodeImage(File(input).readAsBytesSync());
      if (decoded == null) throw const FormatException('Gambar tidak bisa dibaca.');
      var im = img.bakeOrientation(decoded);
      if (math.max(im.width, im.height) > 2400) {
        im = img.copyResize(im,
            width: im.width >= im.height ? 2400 : null, height: im.height > im.width ? 2400 : null);
      }
      File(output).writeAsBytesSync(img.encodeJpg(stamp(im, text), quality: 90));
    });
  }
}
