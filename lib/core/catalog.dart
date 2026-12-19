import 'package:material_ui/material_ui.dart';

/// The five main tabs of the app shell.
enum StudioTab { home, pdf, video, image, developer }

extension StudioTabX on StudioTab {
  int get index0 => index;
  String get label => switch (this) {
    StudioTab.home => 'الرئيسية',
    StudioTab.pdf => 'PDF',
    StudioTab.video => 'فيديو',
    StudioTab.image => 'صور',
    StudioTab.developer => 'المطور',
  };
}

/// Media family a tool belongs to (Tools screen categories). [other] means
/// "not set explicitly" — see [ToolDefX.resolvedCategory], which derives the
/// real family from the tool id prefix / tab so existing entries need no
/// per-tool edits.
enum ToolCategory { pdf, video, audio, image, other }

extension ToolCategoryX on ToolCategory {
  String get label => switch (this) {
    ToolCategory.pdf => 'PDF',
    ToolCategory.video => 'فيديو',
    ToolCategory.audio => 'صوت',
    ToolCategory.image => 'صور',
    ToolCategory.other => 'أخرى',
  };
}

/// One editable tool inside a studio. The catalog is the single source of
/// truth used by Home, global search, favorites and the AI assistant.
class ToolDef {
  const ToolDef({
    required this.id,
    required this.tab,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.keywords,
    required this.help,
    this.category = ToolCategory.other,
    this.popular = false,
    this.tags = const [],
  });

  final String id;
  final StudioTab tab;
  final String title;
  final String subtitle;
  final IconData icon;

  /// Arabic search / intent keywords (Egyptian dialect included).
  final List<String> keywords;

  /// One short explanation shown on long-press and by the assistant.
  final String help;

  /// Explicit media family; [ToolCategory.other] = derive it (default, so
  /// all 81 existing entries keep working untouched).
  final ToolCategory category;

  /// Explicit «الأشهر» flag; [kPopularToolIds] also counts (see isPopular).
  final bool popular;

  /// Extra filter/search tags beyond [keywords] (see effectiveTags).
  final List<String> tags;
}

const List<ToolDef> kTools = [
  // ---------------- PDF ----------------
  ToolDef(
    id: 'pdf_view',
    tab: StudioTab.pdf,
    title: 'عرض PDF',
    subtitle: 'افتح وتصفح صفحات أي ملف',
    icon: Icons.picture_as_pdf_rounded,
    keywords: ['عرض', 'افتح', 'اقرأ', 'قراءة', 'تصفح', 'معاينة', 'شوف'],
    help: 'اختر ملف PDF وتصفح صفحاته بالسحب، مع تكبير بإصبعين.',
  ),
  ToolDef(
    id: 'pdf_merge',
    tab: StudioTab.pdf,
    title: 'دمج ملفات PDF',
    subtitle: 'اجمع كذا ملف في ملف واحد',
    icon: Icons.merge_type_rounded,
    keywords: ['دمج', 'اجمع', 'ضم', 'توحيد', 'ملفات'],
    help: 'اختر ملفين أو أكثر، رتبهم، وادمجهم في ملف PDF واحد.',
  ),
  ToolDef(
    id: 'pdf_split',
    tab: StudioTab.pdf,
    title: 'تقسيم واستخراج صفحات',
    subtitle: 'استخرج صفحات معينة من الملف',
    icon: Icons.call_split_rounded,
    keywords: ['تقسيم', 'قص', 'استخراج', 'صفحات', 'فصل', 'اقسم'],
    help: 'اكتب أرقام الصفحات زي 1-3,5 وسيتم استخراجها في ملف جديد.',
  ),
  ToolDef(
    id: 'pdf_pages',
    tab: StudioTab.pdf,
    title: 'ترتيب وحذف وتدوير الصفحات',
    subtitle: 'نظّم صفحات الملف زي ما تحب',
    icon: Icons.swap_vert_rounded,
    keywords: ['ترتيب', 'حذف', 'تدوير', 'لف', 'نقل', 'تنظيم', 'صفحات'],
    help: 'حرّك الصفحات لفوق وتحت، احذف اللي مش محتاجه، ودوّر أي صفحة.',
  ),
  ToolDef(
    id: 'pdf_add_text',
    tab: StudioTab.pdf,
    title: 'إضافة نص على صفحة',
    subtitle: 'اكتب نص عربي أو إنجليزي على أي صفحة',
    icon: Icons.text_fields_rounded,
    keywords: ['نص', 'اكتب', 'كتابة', 'إضافة كلام', 'عنوان'],
    help: 'اكتب النص واختر الصفحة والمكان والحجم واللون، والنص العربي مدعوم بالكامل.',
  ),
  ToolDef(
    id: 'pdf_watermark',
    tab: StudioTab.pdf,
    title: 'علامة مائية',
    subtitle: 'ختم نصي شفاف على كل الصفحات',
    icon: Icons.water_drop_rounded,
    keywords: ['علامة مائية', 'ختم', 'واترمارك', 'حماية', 'اسمي'],
    help: 'حط اسمك أو كلمة زي «سري» كعلامة مائية مائلة على كل الصفحات.',
  ),
  ToolDef(
    id: 'pdf_stamp_image',
    tab: StudioTab.pdf,
    title: 'ختم صورة على صفحة',
    subtitle: 'حط لوجو أو صورة داخل الملف',
    icon: Icons.image_rounded,
    keywords: ['صورة', 'لوجو', 'ختم صورة', 'شعار'],
    help: 'اختر صورة وحطها على الصفحة اللي تختارها بالحجم المناسب.',
  ),
  ToolDef(
    id: 'pdf_sign',
    tab: StudioTab.pdf,
    title: 'توقيع PDF',
    subtitle: 'ارسم توقيعك وحطه على الملف',
    icon: Icons.draw_rounded,
    keywords: ['توقيع', 'امضاء', 'إمضاء', 'وقع', 'ساين'],
    help: 'ارسم توقيعك بإصبعك وسيتم وضعه على الصفحة اللي تختارها.',
  ),
  ToolDef(
    id: 'pdf_page_numbers',
    tab: StudioTab.pdf,
    title: 'ترقيم الصفحات',
    subtitle: 'أرقام صفحات تلقائية أسفل كل صفحة',
    icon: Icons.format_list_numbered_rounded,
    keywords: ['ترقيم', 'أرقام', 'رقم الصفحة', 'نمرة'],
    help: 'أضف رقم لكل صفحة في الأسفل تلقائيًا.',
  ),
  ToolDef(
    id: 'pdf_blank_page',
    tab: StudioTab.pdf,
    title: 'إضافة صفحة فاضية',
    subtitle: 'صفحة بيضاء في أي مكان',
    icon: Icons.note_add_rounded,
    keywords: ['صفحة فاضية', 'صفحة بيضاء', 'صفحة جديدة'],
    help: 'أضف صفحة فاضية في بداية الملف أو نهايته.',
  ),
  ToolDef(
    id: 'pdf_images_to_pdf',
    tab: StudioTab.pdf,
    title: 'صور إلى PDF',
    subtitle: 'حوّل صورك لملف PDF واحد',
    icon: Icons.photo_library_rounded,
    keywords: ['صور', 'تحويل صور', 'اجمع صور', 'صور pdf'],
    help: 'اختر صورًا وستتحول كل صورة لصفحة في ملف PDF واحد.',
  ),
  ToolDef(
    id: 'pdf_text_to_pdf',
    tab: StudioTab.pdf,
    title: 'إنشاء PDF من نص',
    subtitle: 'اكتب وحول كلامك لملف PDF',
    icon: Icons.note_alt_rounded,
    keywords: ['إنشاء', 'اعمل', 'نص', 'مستند', 'جديد'],
    help: 'اكتب عنوانًا ونصًا وسيتم إنشاء ملف PDF منسق بخط عربي جميل.',
  ),
  ToolDef(
    id: 'pdf_extract_text',
    tab: StudioTab.pdf,
    title: 'استخراج النص',
    subtitle: 'طلّع الكلام من الملف كنص',
    icon: Icons.text_snippet_rounded,
    keywords: ['استخراج نص', 'انسخ', 'الكلام', 'txt'],
    help: 'يستخرج النص المكتوب داخل PDF ويحفظه في ملف نصي.',
  ),
  ToolDef(
    id: 'pdf_password',
    tab: StudioTab.pdf,
    title: 'حماية بكلمة مرور',
    subtitle: 'اقفل ملفك برقم سري',
    icon: Icons.lock_rounded,
    keywords: ['كلمة مرور', 'باسورد', 'حماية', 'قفل', 'رقم سري', 'تشفير'],
    help: 'حط كلمة مرور على الملف، أو افتح ملفًا محميًا واحفظه بدون حماية.',
  ),
  ToolDef(
    id: 'pdf_to_images',
    tab: StudioTab.pdf,
    title: 'PDF إلى صور',
    subtitle: 'حوّل كل صفحة لصورة PNG',
    icon: Icons.collections_rounded,
    keywords: ['تحويل لصور', 'صفحات صور', 'png', 'صور من pdf'],
    help: 'يحوّل صفحات الملف إلى صور PNG عالية الجودة.',
  ),
  ToolDef(
    id: 'pdf_compress',
    tab: StudioTab.pdf,
    title: 'ضغط PDF',
    subtitle: 'قلل حجم الملف للإرسال السريع',
    icon: Icons.compress_rounded,
    keywords: ['ضغط', 'تقليل الحجم', 'اصغر', 'حجم الملف', 'واتساب'],
    help: 'اختر قوة الضغط واحفظ نسخة أصغر من الملف.',
  ),
  ToolDef(
    id: 'pdf_reverse',
    tab: StudioTab.pdf,
    title: 'عكس ترتيب الصفحات',
    subtitle: 'آخر صفحة تبقى الأولى',
    icon: Icons.swap_vert_circle_rounded,
    keywords: ['عكس', 'قلب الترتيب', 'من الاخر', 'ترتيب عكسي'],
    help: 'يعكس ترتيب كل الصفحات: الأخيرة تصبح الأولى.',
  ),
  ToolDef(
    id: 'pdf_duplicate',
    tab: StudioTab.pdf,
    title: 'تكرار الصفحات',
    subtitle: 'كرر كل صفحة أو الملف كله',
    icon: Icons.content_copy_rounded,
    keywords: ['تكرار', 'نسخ صفحات', 'كرر', 'دوبليكيت'],
    help: 'كرر كل صفحة عدد مرات تختاره، أو كرر الملف كله ورا بعضه.',
  ),
  ToolDef(
    id: 'pdf_metadata',
    tab: StudioTab.pdf,
    title: 'بيانات الملف',
    subtitle: 'العنوان والمؤلف والكلمات المفتاحية',
    icon: Icons.info_rounded,
    keywords: ['بيانات', 'عنوان الملف', 'مؤلف', 'ميتاداتا', 'خصائص'],
    help: 'اعرض وعدّل عنوان الملف واسم المؤلف والموضوع والكلمات المفتاحية.',
  ),
  ToolDef(
    id: 'pdf_bates',
    tab: StudioTab.pdf,
    title: 'ترقيم رسمي وتاريخ',
    subtitle: 'ختم رقم متسلسل وتاريخ على كل صفحة',
    icon: Icons.confirmation_number_rounded,
    keywords: ['ترقيم رسمي', 'bates', 'ختم تاريخ', 'رقم متسلسل', 'تسلسل'],
    help: 'ختم زي DOC-0001 في ركن كل صفحة، مع تاريخ اليوم اختياريًا.',
  ),
  ToolDef(
    id: 'pdf_resize_pages',
    tab: StudioTab.pdf,
    title: 'مقاس الصفحات والهوامش',
    subtitle: 'حوّل كل الصفحات لـ A4 أو A5 أو Letter',
    icon: Icons.fit_screen_rounded,
    keywords: ['مقاس صفحة', 'a4', 'a5', 'هوامش', 'حجم الصفحة', 'letter'],
    help: 'ظبط كل الصفحات على مقاس واحد مع هامش تختاره، بدون قص المحتوى.',
  ),
  ToolDef(
    id: 'pdf_header_footer',
    tab: StudioTab.pdf,
    title: 'ترويسة وتذييل',
    subtitle: 'نص ثابت أعلى وأسفل كل صفحة',
    icon: Icons.view_day_rounded,
    keywords: ['ترويسة', 'تذييل', 'هيدر', 'فوتر', 'راس الصفحة'],
    help: 'اكتب نصًا يظهر أعلى كل صفحة أو أسفلها، ويدعم {page} و{total}.',
  ),
  ToolDef(
    id: 'pdf_clean',
    tab: StudioTab.pdf,
    title: 'تنظيف وتسطيح الملف',
    subtitle: 'امسح التعليقات والروابط وثبّت النماذج',
    icon: Icons.cleaning_services_rounded,
    keywords: [
      'تنظيف',
      'تعليقات',
      'روابط',
      'تسطيح',
      'نماذج',
      'flatten',
      'ازالة التعليقات',
    ],
    help: 'يمسح التعليقات والروابط من كل الصفحات، ويقدر يثبّت حقول النماذج عشان ما تتعدلش.',
  ),
  ToolDef(
    id: 'pdf_split_chunks',
    tab: StudioTab.pdf,
    title: 'تقسيم لأجزاء متساوية',
    subtitle: 'كل عدد صفحات في ملف لوحده',
    icon: Icons.content_copy_rounded,
    keywords: ['تقسيم اجزاء', 'كل صفحة ملف', 'فصل الصفحات', 'اجزاء', 'split'],
    help: 'قسّم الملف الكبير لأجزاء: كل 5 صفحات مثلًا في ملف مستقل، أو كل صفحة لوحدها.',
  ),
  ToolDef(
    id: 'pdf_odd_even',
    tab: StudioTab.pdf,
    title: 'صفحات فردية / زوجية',
    subtitle: 'استخرج الفردي بس أو الزوجي بس',
    icon: Icons.format_list_numbered_rtl_rounded,
    keywords: ['فردي', 'زوجي', 'صفحات فردية', 'صفحات زوجية', 'طباعة وجهين'],
    help: 'مفيد للطباعة على وجهين: اطبع الفردي الأول وبعدين الزوجي.',
  ),
  ToolDef(
    id: 'pdf_insert',
    tab: StudioTab.pdf,
    title: 'إدراج ملف داخل ملف',
    subtitle: 'حط ملف PDF تاني في مكان معين',
    icon: Icons.post_add_rounded,
    keywords: ['ادراج', 'حط ملف', 'اضافة ملف داخل', 'insert', 'دمج في مكان'],
    help: 'اختر ملفًا تانيًا وحدد بعد أي صفحة يتحط، وكل صفحاته هتتدرج هناك.',
  ),
  ToolDef(
    id: 'pdf_compare',
    tab: StudioTab.pdf,
    title: 'مقارنة ملفين',
    subtitle: 'الفرق في الصفحات والحجم والبيانات',
    icon: Icons.compare_rounded,
    keywords: ['مقارنة', 'قارن', 'فرق بين ملفين', 'compare', 'ايه الفرق'],
    help: 'قارن ملفين: عدد الصفحات والحجم والعنوان والمؤلف وكمية النص، في تقرير واضح.',
  ),
  ToolDef(
    id: 'pdf_redact',
    tab: StudioTab.pdf,
    title: 'تغطية جزء حساس',
    subtitle: 'مربع أسود فوق أي معلومة',
    icon: Icons.visibility_off_rounded,
    keywords: [
      'تغطية',
      'اخفاء',
      'حجب',
      'جزء حساس',
      'مربع اسود',
      'redact',
      'رقم قومي',
    ],
    help: 'غطّي أي جزء في صفحة بمربع أسود: حدد الصفحة والمكان والحجم بالنسب المئوية.',
  ),
  ToolDef(
    id: 'pdf_print_mode',
    tab: StudioTab.pdf,
    title: 'وضع الطباعة الذكي',
    subtitle: 'رمادي أو أبيض وأسود أو عكس ألوان',
    icon: Icons.print_rounded,
    keywords: [
      'طباعة',
      'رمادي',
      'ابيض واسود',
      'عكس الوان',
      'توفير حبر',
      'grayscale',
    ],
    help: 'حوّل كل الصفحات لرمادي أو أبيض وأسود لتوفير الحبر، أو اعكس الألوان للوضع الليلي.',
  ),
  // ---------------- Video ----------------
  ToolDef(
    id: 'vid_trim',
    tab: StudioTab.video,
    title: 'قص فيديو',
    subtitle: 'اقطع الجزء اللي يعجبك بس',
    icon: Icons.content_cut_rounded,
    keywords: ['قص', 'اقص', 'قطع', 'تقصير', 'جزء'],
    help: 'حرّك مؤشر البداية والنهاية واقص الفيديو بدقة بالثواني.',
  ),
  ToolDef(
    id: 'vid_merge',
    tab: StudioTab.video,
    title: 'دمج فيديوهات',
    subtitle: 'اجمع كذا فيديو في فيديو واحد',
    icon: Icons.video_library_rounded,
    keywords: ['دمج', 'اجمع', 'ضم فيديو', 'توحيد'],
    help: 'اختر فيديوهات ورتبها وسيتم دمجها بجودة موحدة.',
  ),
  ToolDef(
    id: 'vid_audio',
    tab: StudioTab.video,
    title: 'دمج / تغيير الصوت',
    subtitle: 'حط أغنية أو صوتك على الفيديو',
    icon: Icons.library_music_rounded,
    keywords: ['دمج صوت', 'أغنية', 'موسيقى', 'صوت', 'استبدال الصوت', 'ركب صوت'],
    help: 'اختر ملف صوت وادمجه مع الفيديو، أو استبدل الصوت الأصلي، مع تحكم في مستوى كل صوت.',
  ),
  ToolDef(
    id: 'vid_extract_audio',
    tab: StudioTab.video,
    title: 'استخراج الصوت MP3',
    subtitle: 'طلّع الصوت من الفيديو',
    icon: Icons.audiotrack_rounded,
    keywords: ['استخراج صوت', 'mp3', 'الصوت بس', 'حول لصوت'],
    help: 'يستخرج المسار الصوتي من الفيديو كملف MP3.',
  ),
  ToolDef(
    id: 'vid_mute',
    tab: StudioTab.video,
    title: 'كتم الصوت',
    subtitle: 'فيديو صامت تمامًا',
    icon: Icons.volume_off_rounded,
    keywords: ['كتم', 'اسكت', 'بدون صوت', 'شيل الصوت', 'صامت'],
    help: 'يحذف الصوت من الفيديو نهائيًا.',
  ),
  ToolDef(
    id: 'vid_speed',
    tab: StudioTab.video,
    title: 'تسريع / إبطاء',
    subtitle: 'من 0.5x لحد 2x',
    icon: Icons.speed_rounded,
    keywords: ['سرعة', 'تسريع', 'ابطاء', 'سريع', 'بطيء', 'سلو موشن'],
    help: 'غيّر سرعة الفيديو والصوت معًا من نصف السرعة لضعفها.',
  ),
  ToolDef(
    id: 'vid_compress',
    tab: StudioTab.video,
    title: 'ضغط الفيديو',
    subtitle: 'قلل الحجم لسهولة الإرسال',
    icon: Icons.compress_rounded,
    keywords: ['ضغط', 'تقليل الحجم', 'اصغر', 'حجم'],
    help: 'اضغط الفيديو لجودة 720p أو 480p لتقليل حجمه.',
  ),
  ToolDef(
    id: 'vid_rotate',
    tab: StudioTab.video,
    title: 'تدوير وقلب',
    subtitle: 'عدّل اتجاه الفيديو',
    icon: Icons.screen_rotation_rounded,
    keywords: ['تدوير', 'لف', 'قلب', 'اتجاه', 'مقلوب'],
    help: 'دوّر الفيديو 90 درجة أو اقلبه أفقيًا ورأسيًا.',
  ),
  ToolDef(
    id: 'vid_frame',
    tab: StudioTab.video,
    title: 'التقاط صورة من الفيديو',
    subtitle: 'احفظ أي لحظة كصورة',
    icon: Icons.photo_camera_rounded,
    keywords: ['صورة من فيديو', 'لقطة', 'فريم', 'سكرين شوت'],
    help: 'اختر لحظة من الفيديو واحفظها كصورة JPG.',
  ),
  ToolDef(
    id: 'vid_gif',
    tab: StudioTab.video,
    title: 'تحويل إلى GIF',
    subtitle: 'صورة متحركة من مقطعك',
    icon: Icons.gif_box_rounded,
    keywords: ['gif', 'صورة متحركة', 'جيف'],
    help: 'حوّل مقطعًا قصيرًا من الفيديو إلى صورة GIF متحركة.',
  ),
  ToolDef(
    id: 'vid_aspect',
    tab: StudioTab.video,
    title: 'مقاسات السوشيال',
    subtitle: '9:16 ريلز، 1:1، 16:9 يوتيوب',
    icon: Icons.aspect_ratio_rounded,
    keywords: ['ريلز', 'تيك توك', 'مقاس', 'ابعاد', '9:16', 'شورتس', 'انستجرام'],
    help: 'ظبط أبعاد الفيديو للريلز والتيك توك أو اليوتيوب مع تعبئة ذكية.',
  ),
  ToolDef(
    id: 'vid_fade',
    tab: StudioTab.video,
    title: 'تلاشي البداية والنهاية',
    subtitle: 'Fade ناعم للصورة والصوت',
    icon: Icons.gradient_rounded,
    keywords: ['تلاشي', 'فيد', 'fade', 'بداية ناعمة'],
    help: 'أضف ظهورًا واختفاءً تدريجيًا ناعمًا في أول وآخر الفيديو.',
  ),
  ToolDef(
    id: 'vid_volume',
    tab: StudioTab.video,
    title: 'رفع مستوى الصوت',
    subtitle: 'علّي صوت الفيديو الضعيف',
    icon: Icons.volume_up_rounded,
    keywords: ['رفع الصوت', 'تعليه', 'صوت ضعيف', 'اعلى'],
    help: 'ارفع مستوى صوت الفيديو حتى 3 أضعاف.',
  ),
  ToolDef(
    id: 'vid_reverse',
    tab: StudioTab.video,
    title: 'عكس الفيديو',
    subtitle: 'شغّل الأحداث بالمقلوب',
    icon: Icons.replay_rounded,
    keywords: ['عكس', 'رجوع', 'بالمقلوب', 'ريفيرس'],
    help: 'يعكس ترتيب أحداث الفيديو والصوت من النهاية للبداية.',
  ),
  ToolDef(
    id: 'vid_watermark',
    tab: StudioTab.video,
    title: 'علامة مائية على فيديو',
    subtitle: 'حط لوجو على الفيديو',
    icon: Icons.branding_watermark_rounded,
    keywords: ['علامة مائية', 'لوجو', 'ختم فيديو', 'واترمارك'],
    help: 'حط صورة أو لوجو في ركن الفيديو بشفافية تختارها.',
  ),
  ToolDef(
    id: 'vid_crop',
    tab: StudioTab.video,
    title: 'اقتصاص الفيديو',
    subtitle: 'قص أطراف الصورة بنسب مخصصة',
    icon: Icons.crop_rounded,
    keywords: ['اقتصاص', 'قص اطراف', 'كروب', 'تقريب', 'زوم'],
    help: 'قص نسبة من أطراف الفيديو (يمين وشمال وفوق وتحت) لتقريب المشهد.',
  ),
  ToolDef(
    id: 'vid_fps',
    tab: StudioTab.video,
    title: 'تغيير معدل الإطارات',
    subtitle: 'FPS أقل لحجم أصغر أو حركة أنعم',
    icon: Icons.animation_rounded,
    keywords: ['fps', 'اطارات', 'فريمات', 'معدل الاطارات'],
    help: 'حوّل الفيديو إلى 15 أو 24 أو 30 أو 60 إطارًا في الثانية.',
  ),
  ToolDef(
    id: 'vid_enhance',
    tab: StudioTab.video,
    title: 'تحسين الصورة',
    subtitle: 'إضاءة وألوان وحدة وتقليل تشويش',
    icon: Icons.auto_fix_high_rounded,
    keywords: ['تحسين فيديو', 'اضاءة فيديو', 'حدة', 'تشويش', 'جودة الصورة'],
    help: 'ظبط سطوع وتباين وتشبع الفيديو، مع حدة إضافية أو تقليل تشويش.',
  ),
  ToolDef(
    id: 'vid_loop',
    tab: StudioTab.video,
    title: 'تكرار الفيديو',
    subtitle: 'شغّل المقطع كذا مرة ورا بعض',
    icon: Icons.loop_rounded,
    keywords: ['تكرار فيديو', 'لوب', 'كرر المقطع', 'اعادة'],
    help: 'كرر الفيديو من مرتين لعشر مرات في ملف واحد.',
  ),
  ToolDef(
    id: 'aud_trim',
    tab: StudioTab.video,
    title: 'قص ملف صوت',
    subtitle: 'اقطع جزء من أغنية أو تسجيل',
    icon: Icons.content_cut_rounded,
    keywords: ['قص صوت', 'قص اغنيه', 'اقطع صوت', 'جزء من اغنيه'],
    help: 'اختر ملف صوت وحدد البداية والنهاية بالثواني واحفظ الجزء ده بس.',
  ),
  ToolDef(
    id: 'aud_merge',
    tab: StudioTab.video,
    title: 'دمج ملفات صوت',
    subtitle: 'اجمع كذا صوت في ملف واحد',
    icon: Icons.queue_music_rounded,
    keywords: ['دمج اصوات', 'اجمع اغاني', 'ضم صوت', 'دمج ملفات صوت'],
    help: 'اختر ملفات صوت ورتبها وادمجها في ملف MP3 واحد.',
  ),
  ToolDef(
    id: 'aud_convert',
    tab: StudioTab.video,
    title: 'تحويل صيغة الصوت',
    subtitle: 'MP3 وM4A وWAV وOGG',
    icon: Icons.swap_horiz_rounded,
    keywords: ['تحويل صوت', 'صيغة الصوت', 'wav', 'm4a', 'ogg'],
    help: 'حوّل أي ملف صوت لصيغة تانية بجودة تختارها.',
  ),
  ToolDef(
    id: 'vid_boomerang',
    tab: StudioTab.video,
    title: 'بوميرانج',
    subtitle: 'رايح جاي زي بوميرانج إنستجرام',
    icon: Icons.autorenew_rounded,
    keywords: ['بوميرانج', 'boomerang', 'رايح جاي', 'تكرار عكسي'],
    help: 'يشغّل المقطع لقدام وبعدين بالمقلوب في حلقة ناعمة، زي بوميرانج إنستجرام.',
  ),
  ToolDef(
    id: 'vid_loudnorm',
    tab: StudioTab.video,
    title: 'تطبيع مستوى الصوت',
    subtitle: 'صوت متوازن بمعيار يوتيوب',
    icon: Icons.graphic_eq_rounded,
    keywords: [
      'تطبيع الصوت',
      'loudnorm',
      'توازن الصوت',
      'مستوى صوت موحد',
      'صوت يوتيوب',
    ],
    help: 'يظبط مستوى الصوت كله على معيار البث الاحترافي، فمفيش أجزاء عالية وأجزاء واطية.',
  ),
  ToolDef(
    id: 'aud_silence',
    tab: StudioTab.video,
    title: 'إزالة الصمت من التسجيل',
    subtitle: 'اقص السكتات من صوتك تلقائيًا',
    icon: Icons.record_voice_over_rounded,
    keywords: [
      'ازالة الصمت',
      'قص السكتات',
      'صمت',
      'سكوت',
      'silence',
      'مونتاج كلام',
    ],
    help: 'يشيل فترات السكوت الطويلة من أي تسجيل صوتي تلقائيًا، مثالي للشرح والبودكاست والمحاضرات.',
  ),
  ToolDef(
    id: 'vid_contact_sheet',
    tab: StudioTab.video,
    title: 'لوحة لقطات',
    subtitle: 'شبكة صور من لحظات الفيديو',
    icon: Icons.grid_on_rounded,
    keywords: [
      'لوحة لقطات',
      'كونتاكت شيت',
      'شبكة صور',
      'contact sheet',
      'ملخص فيديو',
    ],
    help:
        'يطلّع صورة واحدة فيها شبكة لقطات من كل الفيديو، زي ملخص بصري للمقطع.',
  ),
  ToolDef(
    id: 'vid_waveform',
    tab: StudioTab.video,
    title: 'صورة الموجة الصوتية',
    subtitle: 'شكل صوت الفيديو كصورة أنيقة',
    icon: Icons.multiline_chart_rounded,
    keywords: ['موجة صوتية', 'waveform', 'شكل الصوت', 'رسم صوتي'],
    help: 'يرسم الموجة الصوتية لصوت الفيديو كصورة ملونة تقدر تشاركها أو تستخدمها غلاف.',
  ),
  ToolDef(
    id: 'vid_cinema',
    tab: StudioTab.video,
    title: 'فلاتر سينمائية',
    subtitle: 'أبيض وأسود، كلاسيك، نيجاتيف وحيوي',
    icon: Icons.movie_filter_rounded,
    keywords: [
      'فلتر فيديو',
      'سينمائي',
      'ابيض واسود فيديو',
      'نيجاتيف',
      'كلاسيك',
      'look',
    ],
    help: 'طبّق لوك سينمائي على الفيديو كله: أبيض وأسود أو سيبيا كلاسيك أو عكس ألوان أو ألوان حيوية.',
  ),
  ToolDef(
    id: 'vid_convert',
    tab: StudioTab.video,
    title: 'تحويل صيغة الفيديو',
    subtitle: 'MP4 وMKV وMOV بجودة عالية',
    icon: Icons.swap_horizontal_circle_rounded,
    keywords: ['تحويل فيديو', 'صيغة الفيديو', 'mkv', 'mov', 'mp4', 'convert'],
    help: 'حوّل أي فيديو لصيغة MP4 أو MKV أو MOV عشان يشتغل في أي مكان.',
  ),
  ToolDef(
    id: 'aud_denoise',
    tab: StudioTab.video,
    title: 'تنقية تسجيل صوتي',
    subtitle: 'شيل الوش والضوضاء من صوتك',
    icon: Icons.noise_control_off_rounded,
    keywords: [
      'تنقية صوت',
      'ازالة وش',
      'ضوضاء',
      'نويز',
      'denoise',
      'تسجيل نضيف',
    ],
    help: 'ينضّف التسجيلات الصوتية من الوش والهسهسة وضوضاء الخلفية، مثالي للبودكاست والشرح.',
  ),
  // ---------------- Image ----------------
  ToolDef(
    id: 'img_filters',
    tab: StudioTab.image,
    title: 'فلاتر وتعديلات',
    subtitle: 'فلاتر فخمة وإضاءة وألوان',
    icon: Icons.auto_fix_high_rounded,
    keywords: [
      'فلتر',
      'فلاتر',
      'تعديل',
      'اضاءة',
      'الوان',
      'ابيض واسود',
      'تحسين',
    ],
    help: 'فلاتر جاهزة وتحكم في السطوع والتباين والتشبع والتمويه.',
  ),
  ToolDef(
    id: 'img_crop',
    tab: StudioTab.image,
    title: 'قص وتدوير الصورة',
    subtitle: 'قص بأي مقاس ودوّر بحرية',
    icon: Icons.crop_rotate_rounded,
    keywords: ['قص صورة', 'اقص', 'تدوير', 'مقاس'],
    help: 'قص الصورة بمقاسات جاهزة أو حرة، مع تدوير دقيق.',
  ),
  ToolDef(
    id: 'img_text',
    tab: StudioTab.image,
    title: 'كتابة على الصورة',
    subtitle: 'نص عربي جميل على صورتك',
    icon: Icons.title_rounded,
    keywords: ['كتابة', 'نص على صورة', 'اكتب', 'كلام'],
    help: 'اكتب نصًا عربيًا أو إنجليزيًا على الصورة بالحجم واللون والمكان اللي تحبه.',
  ),
  ToolDef(
    id: 'img_draw',
    tab: StudioTab.image,
    title: 'رسم وتوقيع',
    subtitle: 'ارسم بإصبعك على الصورة',
    icon: Icons.brush_rounded,
    keywords: ['رسم', 'ارسم', 'توقيع', 'شخبطة', 'قلم'],
    help: 'ارسم بحرية على الصورة بألوان وسماكات مختلفة.',
  ),
  ToolDef(
    id: 'img_frame',
    tab: StudioTab.image,
    title: 'إطار وحدود',
    subtitle: 'برواز أنيق حول صورتك',
    icon: Icons.crop_square_rounded,
    keywords: ['اطار', 'برواز', 'حدود', 'frame'],
    help: 'أضف إطارًا ملونًا بسماكة تختارها حول الصورة.',
  ),
  ToolDef(
    id: 'img_resize',
    tab: StudioTab.image,
    title: 'تغيير الحجم والجودة',
    subtitle: 'صغّر أو كبّر واحفظ JPG/PNG/WebP',
    icon: Icons.photo_size_select_large_rounded,
    keywords: ['حجم صورة', 'تصغير', 'تكبير', 'جودة', 'ضغط صورة'],
    help: 'غيّر أبعاد الصورة بنسب جاهزة أو مخصصة وتحكم في جودة الحفظ.',
  ),
  ToolDef(
    id: 'img_collage',
    tab: StudioTab.image,
    title: 'كولاج صور',
    subtitle: 'اجمع 2–4 صور في صورة واحدة',
    icon: Icons.grid_view_rounded,
    keywords: ['كولاج', 'اجمع صور', 'شبكة', 'collage'],
    help: 'اختر من صورتين لأربع صور واجمعهم في شبكة أنيقة.',
  ),
  ToolDef(
    id: 'img_social_pad',
    tab: StudioTab.image,
    title: 'مقاس سوشيال بخلفية ضبابية',
    subtitle: '9:16 و1:1 بدون قص صورتك',
    icon: Icons.smartphone_rounded,
    keywords: ['ستوري', 'ريلز', 'مقاس', 'خلفية ضبابية', 'انستجرام'],
    help: 'حط صورتك كاملة في مقاس ستوري أو بوست مع خلفية ضبابية من نفس الصورة.',
  ),
  ToolDef(
    id: 'img_color_picker',
    tab: StudioTab.image,
    title: 'قطّارة الألوان',
    subtitle: 'اعرف كود أي لون في الصورة',
    icon: Icons.colorize_rounded,
    keywords: ['لون', 'قطارة', 'هيكس', 'hex', 'كود لون'],
    help: 'المس أي نقطة في الصورة لتعرف كود لونها HEX وRGB وتنسخه.',
  ),
  ToolDef(
    id: 'img_batch',
    tab: StudioTab.image,
    title: 'معالجة مجموعة صور',
    subtitle: 'اضغط أو صغّر صور كتير مرة واحدة',
    icon: Icons.burst_mode_rounded,
    keywords: ['مجموعة', 'صور كتير', 'دفعة', 'batch', 'ضغط صور'],
    help: 'اختر صورًا كثيرة واضغطها أو صغّرها كلها مرة واحدة.',
  ),
  ToolDef(
    id: 'img_palette',
    tab: StudioTab.image,
    title: 'لوحة ألوان الصورة',
    subtitle: 'استخرج ألوان صورتك الأساسية',
    icon: Icons.palette_rounded,
    keywords: ['لوحة الوان', 'الوان الصورة', 'باليت', 'palette'],
    help: 'يطلّع أهم ألوان الصورة بأكوادها عشان تنسخها وتستخدمها.',
  ),
  ToolDef(
    id: 'img_rounded',
    tab: StudioTab.image,
    title: 'زوايا دائرية وظل',
    subtitle: 'شكل بطاقة أنيق لصورتك',
    icon: Icons.rounded_corner_rounded,
    keywords: ['زوايا دائرية', 'ظل', 'بطاقة', 'كارت', 'rounded'],
    help: 'دوّر زوايا الصورة وأضف ظلًا ناعمًا، وتحفظ كـ PNG شفاف.',
  ),
  ToolDef(
    id: 'img_convert',
    tab: StudioTab.image,
    title: 'تحويل الصيغة ومسح البيانات',
    subtitle: 'JPG وPNG وWebP وBMP بدون EXIF',
    icon: Icons.swap_horiz_rounded,
    keywords: ['تحويل صورة', 'webp', 'مسح exif', 'خصوصية', 'صيغة الصورة'],
    help: 'حوّل صيغة الصورة وامسح بيانات الموقع والكاميرا المخفية منها.',
  ),
  ToolDef(
    id: 'img_target_size',
    tab: StudioTab.image,
    title: 'ضغط لحجم معين',
    subtitle: 'صورة أصغر من 100KB مثلًا',
    icon: Icons.data_usage_rounded,
    keywords: ['حجم معين', 'اقل من', 'كيلوبايت', 'ضغط لحجم', 'رفع صورة'],
    help: 'حدد الحجم الأقصى بالكيلوبايت وهنضغط الصورة لحد ما توصله.',
  ),
  ToolDef(
    id: 'img_selective',
    tab: StudioTab.image,
    title: 'لون واحد مميز',
    subtitle: 'كل الصورة أبيض وأسود إلا لون',
    icon: Icons.color_lens_rounded,
    keywords: ['لون واحد', 'ابيض واسود جزئي', 'احمر بس', 'selective'],
    help: 'خلّي لونًا واحدًا بس ملون وباقي الصورة أبيض وأسود.',
  ),
  ToolDef(
    id: 'img_censor',
    tab: StudioTab.image,
    title: 'إخفاء جزء حساس',
    subtitle: 'موزاييك أو تمويه فوق أي منطقة',
    icon: Icons.blur_on_rounded,
    keywords: [
      'اخفاء',
      'موزاييك',
      'بكسلة',
      'تمويه وش',
      'خصوصية',
      'pixelate',
      'طمس',
    ],
    help: 'اخفي وش أو رقم أو أي جزء حساس بالموزاييك أو التمويه: حدد مكانه وحجمه بالنسب.',
  ),
  ToolDef(
    id: 'img_effects',
    tab: StudioTab.image,
    title: 'تأثيرات فنية',
    subtitle: 'فينييت، حدّة، ديوتون، جليتش وحبيبات',
    icon: Icons.auto_awesome_rounded,
    keywords: [
      'تاثيرات',
      'فينييت',
      'حدة',
      'شاربن',
      'ديوتون',
      'جليتش',
      'حبيبات فيلم',
      'vignette',
    ],
    help: 'تأثيرات احترافية بلمسة واحدة: فينييت سينمائي، حدّة إضافية، ديوتون بلونين، جليتش، أو حبيبات فيلم.',
  ),
  ToolDef(
    id: 'img_meme',
    tab: StudioTab.image,
    title: 'صانع ميم',
    subtitle: 'نص فوق وتحت بأسلوب الميمات',
    icon: Icons.sentiment_very_satisfied_rounded,
    keywords: ['ميم', 'meme', 'نص فوق وتحت', 'كوميك', 'ضحك'],
    help:
        'اكتب نص فوق الصورة ونص تحتها بخط عريض وحدود سوداء، زي ميمات الإنترنت.',
  ),
  ToolDef(
    id: 'img_grid_split',
    tab: StudioTab.image,
    title: 'تقسيم شبكة إنستجرام',
    subtitle: 'قسّم صورتك 3×3 لبروفايلك',
    icon: Icons.grid_view_rounded,
    keywords: ['شبكة انستجرام', 'تقسيم صورة', 'grid', 'بروفايل', 'مربعات'],
    help: 'قسّم الصورة لمربعات متساوية (3×1 أو 3×2 أو 3×3) عشان تنشرها شبكة في بروفايلك.',
  ),
  ToolDef(
    id: 'img_watermark',
    tab: StudioTab.image,
    title: 'علامة مائية بصورة',
    subtitle: 'ركّب لوجو على صورتك',
    icon: Icons.branding_watermark_rounded,
    keywords: [
      'علامة مائية صورة',
      'لوجو علي صورة',
      'واترمارك صورة',
      'ختم صورة',
    ],
    help: 'حط صورة لوجو في ركن صورتك بالحجم والشفافية اللي تختارهم.',
  ),
  ToolDef(
    id: 'img_auto',
    tab: StudioTab.image,
    title: 'تحسين تلقائي ذكي',
    subtitle: 'إضاءة وألوان وحدة بضغطة واحدة',
    icon: Icons.auto_fix_normal_rounded,
    keywords: ['تحسين تلقائي', 'اوتو', 'تصليح صورة', 'enhance', 'اضاءة تلقائي'],
    help: 'يحلّل إضاءة الصورة ويظبط المستويات والألوان والحدة تلقائيًا.',
  ),
  ToolDef(
    id: 'img_mirror',
    tab: StudioTab.image,
    title: 'مرآة وكليدوسكوب',
    subtitle: 'انعكاس متماثل فني لصورتك',
    icon: Icons.flip_rounded,
    keywords: ['مراية', 'انعكاس', 'كليدوسكوب', 'تماثل', 'mirror'],
    help: 'اعكس نص الصورة على النص التاني لعمل تأثير متماثل فني.',
  ),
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

ToolDef? toolById(String id) {
  for (final t in kTools) {
    if (t.id == id) return t;
  }
  return null;
}

List<ToolDef> toolsOf(StudioTab tab) =>
    kTools.where((t) => t.tab == tab).toList();

/// Tools added in v3.0.0 — shown with a «جديد» badge.
const Set<String> kNewToolIds = {
  'scan_document',
  'pdf_redact_auto',
  'pdf_blank_pages',
  'pdf_split_smart',
  'pdf_form_fill',
  'pdf_crop_pages',
  'pdf_clean',
  'pdf_split_chunks',
  'pdf_odd_even',
  'pdf_insert',
  'pdf_compare',
  'pdf_redact',
  'pdf_print_mode',
  'vid_boomerang',
  'vid_loudnorm',
  'aud_silence',
  'vid_contact_sheet',
  'vid_waveform',
  'vid_cinema',
  'vid_convert',
  'aud_denoise',
  'img_censor',
  'img_effects',
  'img_meme',
  'img_grid_split',
  'img_watermark',
  'img_auto',
  'img_mirror',
};

/// Curated «الأشهر» tools (badge + sorting hint on the Tools screen).
const Set<String> kPopularToolIds = {
  'pdf_view',
  'pdf_merge',
  'pdf_compress',
  'pdf_images_to_pdf',
  'vid_compress',
  'vid_trim',
  'vid_extract_audio',
  'vid_gif',
  'aud_convert',
  'img_filters',
  'img_crop',
  'img_resize',
};

/// All tools of one media family, in catalog order.
List<ToolDef> toolsOfCategory(ToolCategory category) =>
    kTools.where((t) => t.resolvedCategory == category).toList();

extension ToolDefX on ToolDef {
  bool get isNew => kNewToolIds.contains(id);

  bool get isPopular => popular || kPopularToolIds.contains(id);

  /// The tool's media family: the explicit [ToolDef.category] when set,
  /// otherwise derived from the id prefix (aud_* is audio even though it
  /// lives in the video tab), falling back to the tab.
  ToolCategory get resolvedCategory {
    if (category != ToolCategory.other) return category;
    if (id.startsWith('aud_')) return ToolCategory.audio;
    if (id.startsWith('vid_')) return ToolCategory.video;
    if (id.startsWith('pdf_')) return ToolCategory.pdf;
    if (id.startsWith('img_')) return ToolCategory.image;
    return switch (tab) {
      StudioTab.pdf => ToolCategory.pdf,
      StudioTab.video => ToolCategory.video,
      StudioTab.image => ToolCategory.image,
      StudioTab.home || StudioTab.developer => ToolCategory.other,
    };
  }

  /// Explicit [ToolDef.tags] plus search [ToolDef.keywords], de-duplicated.
  List<String> get effectiveTags => {...tags, ...keywords}.toList();

  /// Short numbered steps shown in the help sheet.
  List<String> get steps => kToolSteps[id] ?? _genericSteps;

  List<String> get _genericSteps => switch (tab) {
    StudioTab.pdf => const [
      'اختر ملف PDF من فوق.',
      'ظبط الخيارات اللي تحت الأداة.',
      'اضغط زر التنفيذ، والنتيجة هتتحفظ في مكتبتي.',
    ],
    StudioTab.video => const [
      'اختر فيديو من فوق.',
      'ظبط الخيارات اللي تحت الأداة.',
      'اضغط زر التنفيذ واستنى شريط التقدم يخلص.',
    ],
    StudioTab.image => const [
      'اختر صورة من فوق.',
      'ظبط الخيارات اللي تحت الأداة.',
      'اضغط تطبيق، وبعدين احفظ من قسم الحفظ تحت.',
    ],
    _ => const ['اختر الأداة واتبع الخيارات اللي هتظهر.'],
  };
}

/// Per-tool steps (kept short on purpose — one line each).
const Map<String, List<String>> kToolSteps = {
  'scan_document': [
    'صوّر صفحة بعد صفحة أو اختر صورًا من المعرض.',
    'اقتصص وحسّن كل صفحة ورتّبها.',
    'اضغط إنشاء PDF.',
  ],
  'pdf_redact_auto': [
    'اختر ملف PDF والأنماط الحساسة.',
    'راجع الأماكن المكتشفة على المعاينة.',
    'اضغط تغطية لإزالة النص فعليًا.',
  ],
  'pdf_blank_pages': [
    'اختر ملف PDF.',
    'ظبط حساسية الفراغ وراجع المصغرات.',
    'اضغط حذف الصفحات الفاضية.',
  ],
  'pdf_split_smart': [
    'اختر ملف PDF وطريقة التقسيم.',
    'حدد الحجم الأقصى أو الفواصل.',
    'اضغط تقسيم.',
  ],
  'pdf_form_fill': [
    'اختر نموذج PDF قابلًا للتعبئة.',
    'املأ الحقول الظاهرة.',
    'احفظ نسخة جديدة وفعّل التسطيح لو عايز.',
  ],
  'pdf_crop_pages': [
    'اختر ملف PDF.',
    'حرّك مقابض الاقتصاص على المعاينة.',
    'اختر المقاس واضغط تطبيق.',
  ],
  'pdf_view': [
    'اختر ملف PDF.',
    'اضغط «فتح وعرض الصفحات».',
    'اسحب للتنقل وكبّر بإصبعين.',
  ],
  'pdf_merge': [
    'اضغط «إضافة ملفات PDF» واختر ملفين أو أكثر.',
    'رتّبهم بالأسهم.',
    'اضغط دمج.',
  ],
  'pdf_split': ['اختر الملف.', 'اكتب الصفحات زي 1-3,5.', 'اضغط استخراج.'],
  'pdf_pages': [
    'اختر الملف.',
    'حرّك أو احذف أو دوّر الصفحات.',
    'اضغط حفظ الترتيب.',
  ],
  'pdf_add_text': [
    'اختر الملف واكتب النص.',
    'حدد الصفحة والمكان والحجم واللون.',
    'اضغط إضافة النص وحفظ.',
  ],
  'pdf_watermark': [
    'اختر الملف واكتب كلمة الختم.',
    'ظبط الحجم والشفافية.',
    'اضغط تطبيق على كل الصفحات.',
  ],
  'pdf_stamp_image': [
    'اختر الملف ثم الصورة.',
    'حدد الصفحة والركن والعرض.',
    'اضغط ختم الصورة وحفظ.',
  ],
  'pdf_sign': [
    'اختر الملف.',
    'ارسم توقيعك في المربع.',
    'اختر الصفحة واضغط وضع التوقيع.',
  ],
  'pdf_page_numbers': [
    'اختر الملف.',
    'اختر شكل الرقم.',
    'اضغط ترقيم كل الصفحات.',
  ],
  'pdf_blank_page': [
    'اختر الملف.',
    'اختر في البداية أو النهاية.',
    'اضغط إضافة.',
  ],
  'pdf_images_to_pdf': [
    'اضغط إضافة صور واختر صورك.',
    'رتّبها زي ما تحب.',
    'اضغط إنشاء PDF.',
  ],
  'pdf_text_to_pdf': [
    'اكتب عنوانًا ونصًا.',
    'ظبط حجم الخط.',
    'اضغط إنشاء ملف PDF.',
  ],
  'pdf_extract_text': [
    'اختر الملف.',
    'اضغط استخراج النص.',
    'النتيجة ملف TXT في مكتبتي.',
  ],
  'pdf_password': [
    'اختر الملف.',
    'اكتب كلمة مرور جديدة أو الحالية للإزالة.',
    'اضغط زر الحماية أو الإزالة.',
  ],
  'pdf_to_images': [
    'اختر الملف.',
    'اضغط تحويل كل الصفحات لصور.',
    'كل صفحة هتبقى PNG في مكتبتي.',
  ],
  'pdf_compress': [
    'اختر الملف.',
    'اختر قوة الضغط.',
    'اضغط ضغط واحفظ النسخة الأصغر.',
  ],
  'pdf_reverse': ['اختر الملف.', 'اضغط عكس الترتيب.', 'آخر صفحة هتبقى الأولى.'],
  'pdf_duplicate': [
    'اختر الملف وعدد مرات التكرار.',
    'اختر: كل صفحة ورا نفسها أو الملف كله.',
    'اضغط تكرار وحفظ.',
  ],
  'pdf_metadata': [
    'اختر الملف واضغط قراءة البيانات الحالية.',
    'عدّل العنوان والمؤلف والموضوع.',
    'اضغط حفظ البيانات.',
  ],
  'pdf_bates': [
    'اختر الملف واكتب بادئة زي DOC.',
    'حدد رقم البداية وعدد الخانات.',
    'فعّل التاريخ لو تحب واضغط ختم.',
  ],
  'pdf_resize_pages': [
    'اختر الملف والمقاس A4 أو A5 أو Letter.',
    'ظبط الهامش.',
    'اضغط توحيد المقاس.',
  ],
  'pdf_header_footer': [
    'اختر الملف واكتب نص الترويسة و/أو التذييل.',
    'استخدم {page} لرقم الصفحة و{total} للعدد الكلي.',
    'اضغط تطبيق على كل الصفحات.',
  ],
  'vid_trim': [
    'اختر فيديو.',
    'حرّك مؤشر البداية والنهاية أو اكتب الثواني.',
    'اضغط قص.',
  ],
  'vid_merge': [
    'اختر الفيديوهات ورتبها.',
    'اضغط دمج.',
    'النتيجة فيديو واحد بجودة موحدة.',
  ],
  'vid_audio': [
    'اختر فيديو ثم ملف صوت.',
    'اختر دمج أو استبدال وظبط المستويات.',
    'اضغط تنفيذ.',
  ],
  'vid_extract_audio': ['اختر فيديو فيه صوت.', 'اضغط استخراج الصوت MP3.'],
  'vid_mute': ['اختر فيديو.', 'اضغط كتم الصوت.'],
  'vid_speed': ['اختر فيديو وحرّك مؤشر السرعة.', 'اضغط تطبيق السرعة.'],
  'vid_compress': [
    'اختر فيديو والجودة 720p أو 480p.',
    'ظبط قوة الضغط.',
    'اضغط ضغط الفيديو.',
  ],
  'vid_rotate': ['اختر فيديو واتجاه التدوير أو القلب.', 'اضغط تطبيق.'],
  'vid_frame': ['اختر فيديو وحرّك مؤشر اللحظة.', 'اضغط التقاط الصورة.'],
  'vid_gif': [
    'اختر فيديو وحدد بداية المقطع ومدته.',
    'ظبط الإطارات والعرض.',
    'اضغط إنشاء GIF.',
  ],
  'vid_aspect': [
    'اختر فيديو والمقاس 9:16 أو 1:1 أو 16:9.',
    'اختر قص أو تعبئة ضبابية.',
    'اضغط تطبيق المقاس.',
  ],
  'vid_fade': ['اختر فيديو ومدة التلاشي.', 'اضغط تطبيق.'],
  'vid_volume': ['اختر فيديو وحرّك مؤشر الرفع.', 'اضغط رفع الصوت.'],
  'vid_reverse': ['اختر مقطعًا قصيرًا.', 'اضغط عكس الفيديو.'],
  'vid_watermark': [
    'اختر فيديو ثم صورة اللوجو.',
    'حدد الركن والحجم والشفافية.',
    'اضغط تطبيق.',
  ],
  'vid_crop': ['اختر فيديو.', 'ظبط نسبة القص من كل جهة.', 'اضغط اقتصاص وحفظ.'],
  'vid_fps': ['اختر فيديو ومعدل الإطارات.', 'اضغط تطبيق.'],
  'vid_enhance': [
    'اختر فيديو.',
    'ظبط الإضاءة والألوان، وفعّل الحدة أو تقليل التشويش.',
    'اضغط تحسين وحفظ.',
  ],
  'vid_loop': ['اختر فيديو وعدد مرات التكرار.', 'اضغط تكرار وحفظ.'],
  'aud_trim': [
    'اختر ملف صوت.',
    'اكتب بداية ونهاية الجزء بالثواني.',
    'اضغط قص الصوت.',
  ],
  'aud_merge': ['اختر ملفات الصوت ورتبها.', 'اضغط دمج الأصوات.'],
  'aud_convert': [
    'اختر ملف صوت والصيغة الجديدة.',
    'ظبط الجودة لو متاحة.',
    'اضغط تحويل.',
  ],
  'img_filters': [
    'اختر صورة وفلترًا جاهزًا.',
    'ظبط الإضاءة والألوان بالمؤشرات.',
    'اضغط تطبيق التعديلات.',
  ],
  'img_crop': [
    'اختر صورة.',
    'قص بمقاس جاهز أو حر، ودوّر أو اقلب.',
    'احفظ من تحت.',
  ],
  'img_text': [
    'اختر صورة واكتب النص.',
    'ظبط الحجم واللون والمكان.',
    'اضغط إضافة النص.',
  ],
  'img_draw': [
    'اختر صورة ولون القلم وسماكته.',
    'ارسم بإصبعك.',
    'اضغط تثبيت الرسم.',
  ],
  'img_frame': ['اختر صورة ولون الإطار وسماكته.', 'اضغط إضافة الإطار.'],
  'img_resize': ['اختر صورة ونسبة الحجم.', 'اضغط تطبيق الحجم الجديد.'],
  'img_collage': [
    'اختر من صورتين لأربع صور.',
    'ظبط المسافة بينهم.',
    'اضغط إنشاء الكولاج.',
  ],
  'img_social_pad': ['اختر صورة والمقاس.', 'اضغط تطبيق مقاس السوشيال.'],
  'img_color_picker': ['اختر صورة.', 'المس أي نقطة فيها.', 'انسخ كود اللون.'],
  'img_batch': [
    'اختر مجموعة صور.',
    'ظبط نسبة التصغير والجودة.',
    'اضغط معالجة وحفظ الكل.',
  ],
  'img_palette': [
    'اختر صورة.',
    'اضغط استخراج الألوان.',
    'المس أي لون لنسخ كوده.',
  ],
  'img_rounded': [
    'اختر صورة ودرجة تدوير الزوايا.',
    'فعّل الظل لو تحب.',
    'اضغط تطبيق واحفظ PNG.',
  ],
  'img_convert': [
    'اختر صورة والصيغة الجديدة.',
    'اضغط تحويل ومسح البيانات.',
    'النتيجة بدون بيانات موقع أو كاميرا.',
  ],
  'img_target_size': [
    'اختر صورة والحجم الأقصى بالكيلوبايت.',
    'اضغط ضغط للحجم المطلوب.',
    'احفظ من تحت.',
  ],
  'img_selective': [
    'اختر صورة واللون اللي يفضل ملون.',
    'ظبط قوة التحديد.',
    'اضغط تطبيق.',
  ],
  // ---- v3 tools ----
  'pdf_clean': [
    'اختر الملف.',
    'فعّل مسح التعليقات و/أو تسطيح النماذج.',
    'اضغط تنظيف وحفظ.',
  ],
  'pdf_split_chunks': [
    'اختر الملف وعدد صفحات كل جزء.',
    'اضغط تقسيم.',
    'كل جزء هيتحفظ ملف لوحده في مكتبتي.',
  ],
  'pdf_odd_even': ['اختر الملف.', 'اختر فردي أو زوجي.', 'اضغط استخراج.'],
  'pdf_insert': [
    'اختر الملف الأساسي من فوق.',
    'اختر الملف اللي هيتدرج وحدد بعد أي صفحة.',
    'اضغط إدراج وحفظ.',
  ],
  'pdf_compare': [
    'اختر الملف الأول من فوق.',
    'اختر الملف التاني للمقارنة.',
    'اضغط مقارنة وشوف التقرير.',
  ],
  'pdf_redact': [
    'اختر الملف ورقم الصفحة.',
    'ظبط مكان المربع وحجمه بالمؤشرات.',
    'اضغط تغطية وحفظ.',
  ],
  'pdf_print_mode': [
    'اختر الملف ووضع الطباعة.',
    'اختر جودة الصفحات.',
    'اضغط تحويل وحفظ.',
  ],
  'vid_boomerang': ['اختر مقطعًا قصيرًا.', 'اضغط إنشاء بوميرانج.'],
  'vid_loudnorm': ['اختر فيديو فيه صوت.', 'اضغط تطبيع الصوت.'],
  'aud_silence': [
    'اختر ملف التسجيل الصوتي.',
    'ظبط حساسية اكتشاف الصمت.',
    'اضغط إزالة الصمت.',
  ],
  'vid_contact_sheet': [
    'اختر فيديو وعدد اللقطات.',
    'اضغط إنشاء لوحة اللقطات.',
    'النتيجة صورة واحدة في مكتبتي.',
  ],
  'vid_waveform': ['اختر فيديو فيه صوت.', 'اضغط رسم الموجة الصوتية.'],
  'vid_cinema': ['اختر فيديو والفلتر السينمائي.', 'اضغط تطبيق الفلتر.'],
  'vid_convert': ['اختر فيديو والصيغة الجديدة.', 'اضغط تحويل.'],
  'aud_denoise': [
    'اختر ملف التسجيل الصوتي.',
    'ظبط قوة التنقية.',
    'اضغط تنقية وحفظ.',
  ],
  'img_censor': [
    'اختر صورة وطريقة الإخفاء.',
    'ظبط مكان المنطقة وحجمها.',
    'اضغط إخفاء الجزء.',
  ],
  'img_effects': ['اختر صورة والتأثير.', 'ظبط القوة.', 'اضغط تطبيق التأثير.'],
  'img_meme': [
    'اختر صورة واكتب نص فوق و/أو تحت.',
    'ظبط حجم الخط.',
    'اضغط إنشاء الميم.',
  ],
  'img_grid_split': [
    'اختر صورة ومقاس الشبكة.',
    'اضغط تقسيم وحفظ المربعات.',
    'انشر المربعات بالترتيب من آخر مربع لأول مربع.',
  ],
  'img_watermark': [
    'اختر صورة ثم صورة اللوجو.',
    'حدد الركن والحجم والشفافية.',
    'اضغط تركيب العلامة.',
  ],
  'img_auto': ['اختر صورة.', 'ظبط قوة التحسين.', 'اضغط تحسين تلقائي.'],
  'img_mirror': ['اختر صورة واتجاه المرآة.', 'اضغط تطبيق المرآة.'],
};

/// Normalizes Arabic text for search/intent matching: strips diacritics and
/// tatweel, unifies alef/ya/ta-marbuta forms, lowercases Latin.
String normalizeArabic(String input) {
  var s = input.toLowerCase().trim();
  s = s.replaceAll(RegExp(r'[\u064B-\u0652\u0640]'), '');
  s = s
      .replaceAll(RegExp(r'[إأآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');
  s = s.replaceAll(RegExp(r'[^\u0621-\u064A0-9a-z: ]'), ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

/// Scores a tool against a normalized query. Higher is better, 0 = no match.
int toolMatchScore(ToolDef tool, String normalizedQuery) {
  if (normalizedQuery.isEmpty) return 0;
  var score = 0;
  final title = normalizeArabic(tool.title);
  if (title.contains(normalizedQuery)) score += 50;
  for (final kw in tool.keywords) {
    final k = normalizeArabic(kw);
    if (normalizedQuery.contains(k)) score += 10 + k.length;
    if (k.contains(normalizedQuery) && normalizedQuery.length >= 2) {
      score += 6;
    }
  }
  // Word overlap with title/subtitle.
  final words = normalizedQuery.split(' ');
  final hay = '$title ${normalizeArabic(tool.subtitle)}';
  for (final w in words) {
    if (w.length >= 3 && hay.contains(w)) score += 4;
  }
  return score;
}

List<ToolDef> searchTools(String query) {
  final q = normalizeArabic(query);
  if (q.isEmpty) return const [];
  final scored = <(ToolDef, int)>[];
  for (final t in kTools) {
    final s = toolMatchScore(t, q);
    if (s > 0) scored.add((t, s));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return scored.map((e) => e.$1).toList();
}
