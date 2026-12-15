part of '../home_story_ring.dart';

// 'free' halkası (ücretsiz kurslar): görülmemiş dilim zümrüt yeşili (etkinliğin açık yeşilinden ayrı), disk açık
// nane (her temada pastel: çizim koyu çizgili). Çizim hediye kutusu: beyaz kutu ve kapak, yeşil kurdele ve fiyonk,
// sarı parıltı.
Color _freeRingColor(AppPalette p) => p.success;
Color _freeRingDisc(AppPalette p) => AppPalette.light.successSoft;
const _freeRingArt =
    '<svg viewBox="0 0 40 40">'
    '<path d="M20 13.5c-1.6-4.8-7.4-7-8.6-3.8-.9 2.4 3.2 3.8 8.6 3.8zM20 13.5c1.6-4.8 7.4-7 8.6-3.8.9 2.4-3.2 3.8-8.6 3.8z" fill="#1FA463" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
    '<rect x="9" y="20.5" width="22" height="13.5" rx="2" fill="#FFFFFF"/>'
    '<rect x="7" y="13.5" width="26" height="7" rx="2" fill="#FFFFFF"/>'
    '<path d="M17.5 13.5h5V34h-5z" fill="#1FA463"/>'
    '<path d="M17.5 13.5V34M22.5 13.5V34" stroke="#14121F" stroke-width="1.4"/>'
    '<rect x="9" y="20.5" width="22" height="13.5" rx="2" fill="none" stroke="#14121F" stroke-width="1.8"/>'
    '<rect x="7" y="13.5" width="26" height="7" rx="2" fill="none" stroke="#14121F" stroke-width="1.8"/>'
    '<circle cx="20" cy="13.5" r="2" fill="#1FA463" stroke="#14121F" stroke-width="1.6"/>'
    '<path d="M32.5 4.5l1 2.5 2.5 1-2.5 1-1 2.5-1-2.5-2.5-1 2.5-1z" fill="#F5A800" stroke="#14121F" stroke-width="1.2" stroke-linejoin="round"/>'
    '</svg>';
