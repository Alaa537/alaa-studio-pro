# بحث GitHub — استلهام مميزات الإصدار 3.0

> تمت دراسة المشاريع التالية على GitHub لاستلهام **المميزات وتجربة الاستخدام فقط**.
> لم يتم نسخ أي كود؛ كل التنفيذ مكتوب من الصفر بالمكتبات الحالية
> (Syncfusion PDF + FFmpegKit + package:image) ويعمل أوفلاين بالكامل.
> انتبه لاختلاف التراخيص (Stirling-PDF open-core، وLosslessCut/HandBrake GPL)
> لو فكرت يومًا في إعادة استخدام كود — إحنا ما عملناش كده.

## المشاريع المدروسة

### PDF
| المشروع | الرابط | أبرز ما استلهمناه |
|---|---|---|
| Stirling-PDF (~99k نجمة) | https://github.com/Stirling-Tools/Stirling-PDF | تنوع الأدوات: حجب/Redaction، تقسيم، تنظيف، تحويل لرمادي للطباعة، مقارنة |
| pdf-lib | https://github.com/Hopding/pdf-lib | تسطيح النماذج (Flatten Forms)، نسخ صفحات بين ملفات (إدراج) |
| PDF.js (Mozilla) | https://github.com/mozilla/pdf.js/ | تجربة العرض والبحث داخل النص |

### فيديو / صوت / FFmpeg
| المشروع | الرابط | أبرز ما استلهمناه |
|---|---|---|
| LosslessCut (~47k نجمة) | https://github.com/mifi/lossless-cut/ | اكتشاف الصمت، تغيير الحاوية (Remux/Convert)، لقطات |
| Auto-Editor | https://github.com/WyattBlue/auto-editor | إزالة الصمت بعتبة dB قابلة للضبط مع هامش طبيعي |
| HandBrake | https://github.com/HandBrake/HandBrake | Presets حسب الهدف بدل إعدادات ترميز معقدة، تحويل صيغ |
| FFmpeg filters | https://ffmpeg.org/ffmpeg-filters.html | loudnorm (EBU R128)، silenceremove، afftdn، tile، showwavespic، negate/colorbalance |

### صور / UI
| المشروع | الرابط | أبرز ما استلهمناه |
|---|---|---|
| pro_image_editor | https://github.com/hm21/pro_image_editor | Tune/فلاتر، Blur موضعي للخصوصية، ثيمات، معالجة بـ Isolates |
| extended_image | https://github.com/fluttercandies/extended_image | قص بنسب جاهزة، Undo/Redo، زوم |
| flutter_image_editor | https://github.com/fluttercandies/flutter_image_editor | عمليات برمجية: دمج صور، كولاج، نص |
| PhotoEditor (Android) | https://github.com/burhanrashid52/PhotoEditor | تجربة Stories: فلاتر فورية ونصوص وستيكرز |
| material_3_expressive | https://github.com/paadevelopments/material_3_expressive | حركة نابضة عند الضغط، مؤشرات اختيار متحركة، Haptics |

## ما تم تطبيقه فعليًا في 3.0

- **PDF:** تنظيف التعليقات/الروابط + تسطيح النماذج (pdf-lib/Stirling)،
  تقسيم لأجزاء، فردي/زوجي، إدراج ملف داخل ملف، مقارنة ملفين بتقرير،
  تغطية جزء حساس مع معاينة + تحذير صادق وبديل أقوى (وضع الطباعة يعيد رسم
  الصفحات)، وضع طباعة رمادي/أبيض وأسود/عكس ألوان (Stirling).
- **فيديو/صوت:** بوميرانج، تطبيع صوت loudnorm بمعيار البث، إزالة صمت
  التسجيلات بعتبة dB (Auto-Editor)، تنقية تسجيل afftdn، لوحة لقطات tile
  (Contact Sheet)، موجة صوتية showwavespic، فلاتر سينمائية، تحويل صيغ
  MP4/MKV/MOV (HandBrake/LosslessCut).
- **صور:** إخفاء حساس موزاييك/تمويه (pro_image_editor)، تأثيرات فنية
  (فينييت/حدة/ديوتون/جليتش/حبيبات)، صانع ميم، شبكة إنستجرام، علامة مائية
  بصورة، تحسين تلقائي بتحليل الهيستوجرام، مرآة/كليدوسكوب.
- **UI/UX:** وضع فاتح/داكن/نظام، انتقالات Fade-Through، تبديل لوحات ناعم،
  شريط تقدم متدرج، مؤشر تنقل متحرك، ضغطات نابضة (Material 3 Expressive).

## أفكار مؤجلة (لم تُنفذ بعد، بصراحة)

- Pipelines: سلسلة عمليات متتابعة محفوظة (Stirling) — قوية لكن تحتاج تصميم UX.
- قص فيديو بدون إعادة ترميز كخيار سريع (LosslessCut) — القص الحالي دقيق بإعادة ترميز.
- ملء نماذج PDF تفاعليًا وBookmarks (pdf-lib).
- إزالة صمت من **الفيديو** نفسه بمزامنة صوت/صورة (تحتاج تحليل silencedetect
  وبناء مقاطع trim/concat) — الحالي للصوت فقط عشان ما نكسرش التزامن.
- LUT ‏(.cube) وChroma Key للفيديو.
