/// كتالوج الملصقات والأشكال والأسهم والإطارات والإيموجي كعناصر.
/// الأشكال تُرسم متجهيًا (Canvas) في المعاينة وفي PNG التصدير بنفس
/// الراسم، فلا اختلاف بين ما يراه المستخدم وما يُصدَّر.
library;

import 'edit_project_doc.dart';

class EditStickerDef {
  const EditStickerDef({
    required this.id,
    required this.label,
    required this.kind,
    this.glyph = '',
  });
  final String id;
  final String label;
  final EditElementKind kind;

  /// للإيموجي فقط: الحرف نفسه.
  final String glyph;
}

const List<EditStickerDef> kEditStickers = [
  // أشكال
  EditStickerDef(id: 'shape_circle', label: 'دائرة', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_ring', label: 'حلقة', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_square', label: 'مربع', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_rounded', label: 'مستطيل دائري', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_triangle', label: 'مثلث', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_star', label: 'نجمة', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_heart', label: 'قلب', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_diamond', label: 'معيّن', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_hexagon', label: 'سداسي', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_burst', label: 'انفجار نجمي', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_line', label: 'خط', kind: EditElementKind.shape),
  EditStickerDef(id: 'shape_banner', label: 'شريط عنوان', kind: EditElementKind.shape),
  // أسهم
  EditStickerDef(id: 'arrow_right', label: 'سهم يمين', kind: EditElementKind.shape),
  EditStickerDef(id: 'arrow_left', label: 'سهم شمال', kind: EditElementKind.shape),
  EditStickerDef(id: 'arrow_up', label: 'سهم فوق', kind: EditElementKind.shape),
  EditStickerDef(id: 'arrow_down', label: 'سهم تحت', kind: EditElementKind.shape),
  EditStickerDef(id: 'arrow_curve', label: 'سهم منحني', kind: EditElementKind.shape),
  EditStickerDef(id: 'arrow_double', label: 'سهم مزدوج', kind: EditElementKind.shape),
  // إطارات
  EditStickerDef(id: 'frame_simple', label: 'إطار بسيط', kind: EditElementKind.shape),
  EditStickerDef(id: 'frame_rounded', label: 'إطار دائري', kind: EditElementKind.shape),
  EditStickerDef(id: 'frame_double', label: 'إطار مزدوج', kind: EditElementKind.shape),
  EditStickerDef(id: 'frame_corners', label: 'زوايا إطار', kind: EditElementKind.shape),
  EditStickerDef(id: 'frame_dashed', label: 'إطار متقطع', kind: EditElementKind.shape),
  // إيموجي كعناصر
  EditStickerDef(id: 'emoji_fire', label: 'نار', kind: EditElementKind.sticker, glyph: '🔥'),
  EditStickerDef(id: 'emoji_star', label: 'نجمة لامعة', kind: EditElementKind.sticker, glyph: '⭐'),
  EditStickerDef(id: 'emoji_heart', label: 'قلب أحمر', kind: EditElementKind.sticker, glyph: '❤️'),
  EditStickerDef(id: 'emoji_thumbs', label: 'إعجاب', kind: EditElementKind.sticker, glyph: '👍'),
  EditStickerDef(id: 'emoji_clap', label: 'تصفيق', kind: EditElementKind.sticker, glyph: '👏'),
  EditStickerDef(id: 'emoji_laugh', label: 'ضحك', kind: EditElementKind.sticker, glyph: '😂'),
  EditStickerDef(id: 'emoji_wow', label: 'دهشة', kind: EditElementKind.sticker, glyph: '😮'),
  EditStickerDef(id: 'emoji_check', label: 'صح', kind: EditElementKind.sticker, glyph: '✅'),
  EditStickerDef(id: 'emoji_cross', label: 'خطأ', kind: EditElementKind.sticker, glyph: '❌'),
  EditStickerDef(id: 'emoji_bell', label: 'جرس', kind: EditElementKind.sticker, glyph: '🔔'),
  EditStickerDef(id: 'emoji_rocket', label: 'صاروخ', kind: EditElementKind.sticker, glyph: '🚀'),
  EditStickerDef(id: 'emoji_crown', label: 'تاج', kind: EditElementKind.sticker, glyph: '👑'),
];

EditStickerDef? stickerById(String id) {
  for (final s in kEditStickers) {
    if (s.id == id) return s;
  }
  return null;
}

bool isFrameSticker(String id) => id.startsWith('frame_');
