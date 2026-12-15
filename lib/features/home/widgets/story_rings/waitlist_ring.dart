part of '../home_story_ring.dart';

// 'waitlist' halkası (Sıra sende): görülmemiş dilim mercan kırmızısı (acil; fırsatın pembesinden ve kursun sarısından
// ayrı), disk her temada açık pastel; çizim sıra fişi ve mercan rozette onay işareti.
Color _waitlistRingColor(AppPalette p) => p.error;
Color _waitlistRingDisc(AppPalette p) => AppPalette.light.errorSoft;

/// Sıra fişi (yan çentikli, kesik çizgili; üstte sarı numara alanı) ve sağ altta mercan rozette beyaz onay.
const _waitlistRingArt =
    '<svg viewBox="0 0 40 40"><g transform="rotate(-8 19 20)">'
    '<path d="M12 6h14a3 3 0 0 1 3 3v8a3 3 0 0 0 0 6v8a3 3 0 0 1-3 3H12a3 3 0 0 1-3-3v-8a3 3 0 0 0 0-6V9a3 3 0 0 1 3-3z" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
    '<rect x="13" y="9.5" width="12" height="5" rx="1.3" fill="#F5A800"/>'
    '<path d="M13 20h12" stroke="#14121F" stroke-width="1.4" stroke-dasharray="2 2"/>'
    '<path d="M13 25.5h7M13 29h4.5" stroke="#14121F" stroke-width="1.5" stroke-linecap="round"/></g>'
    '<circle cx="28.5" cy="28.5" r="6.8" fill="#E5484D" stroke="#14121F" stroke-width="1.8"/>'
    '<path d="M25.4 28.6l2.2 2.2 4.1-4.3" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>';
