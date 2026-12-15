part of '../home_story_ring.dart';

// 'lesson' halkası (Dersin): görülmemiş dilim ders kartının mavisi, açık mavi disk (iki temada da pastel) ve çalar saat
// çizimi (sarı zilli beyaz kadran, mavi çentikler, pembe göbek).
Color _lessonRingColor(AppPalette p) => const Color(0xFF3D7FD9);
Color _lessonRingDisc(AppPalette p) => const Color(0xFFDDE9FB);
const _lessonRingArt =
    '<svg viewBox="0 0 40 40">'
    '<path d="M8.5 13.5a5 5 0 0 1 7-7z" fill="#F5A800" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
    '<path d="M31.5 13.5a5 5 0 0 0-7-7z" fill="#F5A800" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
    '<path d="M13 31l-3 4M27 31l3 4" stroke="#14121F" stroke-width="1.8" stroke-linecap="round"/>'
    '<circle cx="20" cy="22" r="12" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8"/>'
    '<path d="M20 12.8v2M20 29.2v2M10.8 22h2M27.2 22h2" stroke="#3D7FD9" stroke-width="1.8" stroke-linecap="round"/>'
    '<path d="M20 22v-6.5M20 22l4.5 2.8" stroke="#14121F" stroke-width="2" stroke-linecap="round"/>'
    '<circle cx="20" cy="22" r="1.7" fill="#E0609A" stroke="#14121F" stroke-width="1"/></svg>';
