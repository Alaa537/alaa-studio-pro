import 'package:alaa_studio_pro/core/catalog.dart';
import 'package:alaa_studio_pro/features/assistant/assistant_brain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const brain = AssistantBrain();

  group('intent parsing', () {
    test('قص فيديو -> vid_trim', () {
      expect(brain.respond('عاوز أقص فيديو').toolId, 'vid_trim');
    });
    test('دمج صوت -> vid_audio', () {
      expect(brain.respond('دمج صوت على الفيديو').toolId, 'vid_audio');
      expect(brain.respond('عاوز اركب اغنيه علي فيديو').toolId, 'vid_audio');
    });
    test('علامة مائية -> pdf_watermark, على فيديو -> vid_watermark', () {
      expect(brain.respond('أضيف علامة مائية').toolId, 'pdf_watermark');
      expect(brain.respond('علامة مائية على فيديو').toolId, 'vid_watermark');
    });
    test('دمج ملفات PDF -> pdf_merge', () {
      expect(brain.respond('عاوز ادمج ملفات pdf').toolId, 'pdf_merge');
    });
    test('توقيع -> pdf_sign', () {
      expect(brain.respond('عاوز اوقع على ملف').toolId, 'pdf_sign');
    });
    test('كلمة مرور -> pdf_password', () {
      expect(brain.respond('احمي ملف بكلمة مرور').toolId, 'pdf_password');
    });
    test('كولاج -> img_collage', () {
      expect(brain.respond('اعمل كولاج صور').toolId, 'img_collage');
    });
    test('اكتب على صورة -> img_text', () {
      expect(brain.respond('عاوز اكتب على صورة').toolId, 'img_text');
    });
    test('GIF -> vid_gif', () {
      expect(brain.respond('حول الفيديو لصورة متحركة gif').toolId, 'vid_gif');
    });
    test('ريلز -> vid_aspect', () {
      expect(brain.respond('عاوز مقاس ريلز').toolId, 'vid_aspect');
    });
    test('استخراج الصوت -> vid_extract_audio', () {
      expect(
        brain.respond('طلع الصوت من الفيديو mp3').toolId,
        'vid_extract_audio',
      );
    });
    test('مكتبتي -> library route', () {
      expect(brain.respond('فين ملفاتي؟').route, 'library');
    });
    test('المطور -> developer route', () {
      expect(
        brain.respond('ازاي اتواصل مع المطور على تليجرام').route,
        'developer',
      );
    });
    test('الإعدادات -> settings route', () {
      expect(
        brain.respond('عاوز اغير لون التطبيق من الاعدادات').route,
        'settings',
      );
    });
    test('greeting and fallback have chips', () {
      final hello = brain.respond('سلام عليكم');
      expect(hello.text, isNotEmpty);
      expect(hello.chips, isNotEmpty);
      final unknown = brain.respond('زززز قققق');
      expect(unknown.toolId, isNull);
      expect(unknown.chips, isNotEmpty);
    });
    test('every catalog tool is reachable by its title', () {
      for (final tool in kTools) {
        final reply = brain.respond(tool.title);
        expect(
          reply.toolId,
          tool.id,
          reason: 'title "${tool.title}" should open ${tool.id}',
        );
      }
    });
  });

  group('catalog search', () {
    test('normalizeArabic unifies forms', () {
      expect(normalizeArabic('إضافةُ صُورةٍ'), 'اضافه صوره');
    });
    test('search finds trim by قص', () {
      final results = searchTools('قص فيديو');
      expect(results.first.id, 'vid_trim');
    });
    test('search finds watermark', () {
      final results = searchTools('علامة مائية');
      expect(results.map((t) => t.id), contains('pdf_watermark'));
    });
  });
}
