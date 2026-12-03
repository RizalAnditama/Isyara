import 'package:flutter_test/flutter_test.dart';
import 'package:isyara_app/models/recognition_models.dart';
import 'package:isyara_app/services/gloss_rewriter_service.dart';

void main() {
  final rewriter = GlossRewriterService();

  group('GlossRewriterService — Two-Way BISINDO Gloss <-> Indonesian', () {
    test('Reorders Topic-Comment glosses into natural Indonesian', () {
      expect(
        rewriter.rewriteGlossToIndonesian(['STASIUN', 'DIMANA', 'TOLONG']),
        'Permisi, di mana arah menuju stasiun?',
      );
      expect(
        rewriter.rewriteGlossToIndonesian(['KEMARIN', 'SAYA', 'SAKIT']),
        'Kemarin saya sakit.',
      );
    });

    test('Applies Question and Negation Non-Manual Markers (NMM)', () {
      expect(
        rewriter.rewriteGlossToIndonesian(
          ['SAYA', 'BELAJAR'],
          nmm: NmmMarker.question,
        ),
        'Saya belajar?',
      );
      expect(
        rewriter.rewriteGlossToIndonesian(
          ['SAYA', 'BERANGKAT'],
          nmm: NmmMarker.negation,
        ),
        'Saya tidak berangkat.',
      );
    });

    test('Prunes stopwords and affixes in Indonesian -> BISINDO Gloss', () {
      final gloss = rewriter.rewriteIndonesianToGloss(
        'Saya sedang mencari ruang di mana ya?',
      );
      expect(gloss, containsAllInOrder(['SAYA', 'CARI', 'RUANG', 'DI MANA']));
      expect(gloss, isNot(contains('SEDANG')));
      expect(gloss, isNot(contains('YA')));
    });

    test('Preserves multi-word Terima Kasih lexical unit', () {
      final gloss = rewriter.rewriteIndonesianToGloss('Terima kasih banyak ya');
      expect(gloss, contains('TERIMA KASIH'));
    });
  });
}
