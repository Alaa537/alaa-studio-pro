import 'package:material_ui/material_ui.dart';

import '../../../core/catalog.dart';

/// ToolDef entries for v5 part 3 (scanner) + part 4 (smart PDF).
/// The coordinator merges [kSmartToolDefs] into the catalog / home /
/// assistant; ids are new and never collide with the existing 81.
///
/// Hidden on purpose: «استخراج صور PDF» (would-be id
/// pdf_extract_images) is NOT registered — syncfusion_flutter_pdf
/// 36.1.28 has no image-extraction API (no PdfImageExtractor /
/// extractImages anywhere in the package), and rendering pages is
/// already covered by pdf_to_images. Register it only when a real
/// extractor exists.
const List<ToolDef> kSmartToolDefs = [
  ToolDef(
    id: 'scan_document',
    tab: StudioTab.pdf,
    title: 'ماسح المستندات',
    subtitle: 'صوّر الورق وحوّله PDF نضيف',
    icon: Icons.document_scanner_rounded,
    keywords: ['مسح', 'ماسح', 'سكانر', 'تصوير مستند', 'ورق', 'scan', 'scanner'],
    help:
        'صوّر صفحة بعد صفحة أو اختر صورًا، اقتصص وحسّن كل صفحة '
        '(مستند/رمادي/أبيض وأسود)، رتّبها واحفظها PDF. المسودة '
        'تتحفظ تلقائيًا وتقدر تكملها بعدين.',
    category: ToolCategory.pdf,
    popular: true,
    tags: ['جديد', 'مسح', 'كاميرا'],
  ),
  ToolDef(
    id: 'pdf_redact_auto',
    tab: StudioTab.pdf,
    title: 'تغطية تلقائية للبيانات الحساسة',
    subtitle: 'يلاقي الإيميلات والأرقام ويخفيها فعليًا',
    icon: Icons.visibility_off_rounded,
    keywords: [
      'تغطية تلقائية',
      'إخفاء',
      'بيانات حساسة',
      'رقم قومي',
      'هاتف',
      'بريد',
      'خصوصية',
      'redact',
    ],
    help:
        'يبحث في نص الملف عن بريد إلكتروني وأرقام هاتف وأرقام '
        'طويلة وكلمات تختارها، يعرض أماكنها للتأكيد، ثم يزيل '
        'النص فعليًا من الصفحات المتأثرة — مش مجرد مربع فوقه.',
    category: ToolCategory.pdf,
    tags: ['جديد', 'خصوصية', 'ذكي'],
  ),
  ToolDef(
    id: 'pdf_blank_pages',
    tab: StudioTab.pdf,
    title: 'كشف وحذف الصفحات الفاضية',
    subtitle: 'ينضّف الملف من الصفحات البيضاء',
    icon: Icons.cleaning_services_rounded,
    keywords: ['صفحات فاضية', 'فارغة', 'بيضاء', 'حذف فاضي', 'تنظيف', 'blank'],
    help:
        'يفحص كل صفحة ويحسب نسبة المحتوى فيها، يعرض المصغرات '
        'للتأكيد، ويحذف الصفحات الفاضية اللي تختارها.',
    category: ToolCategory.pdf,
    tags: ['جديد', 'ذكي'],
  ),
  ToolDef(
    id: 'pdf_split_smart',
    tab: StudioTab.pdf,
    title: 'تقسيم ذكي',
    subtitle: 'بالحجم الأقصى أو عند الصفحات الفاضية',
    icon: Icons.call_split_rounded,
    keywords: ['تقسيم ذكي', 'حجم', 'ميجا', 'أجزاء', 'فاصل', 'split'],
    help:
        'يقسم الملف لأجزاء كل جزء لا يتجاوز حجمًا تختاره '
        '(مناسب للإرسال)، أو يقسم عند كل صفحة فاضية كفاصل بين '
        'المستندات الممسوحة معًا.',
    category: ToolCategory.pdf,
    tags: ['جديد', 'ذكي'],
  ),
  ToolDef(
    id: 'pdf_form_fill',
    tab: StudioTab.pdf,
    title: 'تعبئة نموذج PDF',
    subtitle: 'املأ الاستمارات القابلة للتعبئة',
    icon: Icons.assignment_rounded,
    keywords: ['نموذج', 'استمارة', 'تعبئة', 'حقول', 'طلب', 'form', 'acroform'],
    help:
        'يقرأ حقول النموذج القابل للتعبئة (نص، اختيار، قائمة) '
        'وتملأها من التطبيق، مع خيار تسطيح الحقول بعد التعبئة.',
    category: ToolCategory.pdf,
    tags: ['جديد', 'نماذج'],
  ),
  ToolDef(
    id: 'pdf_crop_pages',
    tab: StudioTab.pdf,
    title: 'اقتصاص الصفحات وتغيير مقاسها',
    subtitle: 'قص الحواف بالمقابض أو حوّل A4/Letter',
    icon: Icons.crop_rounded,
    keywords: ['اقتصاص صفحات', 'قص حواف', 'مقاس', 'a4', 'letter', 'crop'],
    help:
        'اقتصص كل الصفحات بنفس المقابض على المعاينة لإزالة '
        'الحواف الزائدة، واختياريًا وحّد المقاس على A4 أو Letter.',
    category: ToolCategory.pdf,
    tags: ['جديد', 'ذكي'],
  ),
];

ToolDef smartToolById(String id) =>
    kSmartToolDefs.firstWhere((t) => t.id == id);
