part of '../home_story_ring.dart';

// 'claim' halkası (Kuponların): görülmemiş dilim turuncu (Fırsatlar'ın pembesinden, Sıra sende'nin mercanından ayrı), açık şeftali disk.
// Çizim: beyaz kupon (kesik çizgi, küçük kare kod) ve köşesinde turuncu-kırmızı saat: süresi yaklaşan kod.
Color _claimRingColor(AppPalette p) => const Color(0xFFF07A2E);
Color _claimRingDisc(AppPalette p) => const Color(0xFFFFE7D6);
const _claimRingArt =
    '<svg viewBox="0 0 40 40"><g transform="rotate(-12 18 19)">'
    '<path d="M4 11h26v5a3 3 0 0 0 0 6v5H4v-5a3 3 0 0 0 0-6z" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
    '<path d="M11 12v14" stroke="#14121F" stroke-width="1.4" stroke-dasharray="2 2"/>'
    '<rect x="14.5" y="14" width="4" height="4" rx=".8" fill="#14121F"/>'
    '<rect x="20.5" y="14" width="4" height="4" rx=".8" fill="#14121F"/>'
    '<rect x="14.5" y="20" width="4" height="4" rx=".8" fill="#14121F"/></g>'
    '<path d="M23.2 21.6l-1.8-1.8M32.8 21.6l1.8-1.8" stroke="#14121F" stroke-width="1.8" stroke-linecap="round"/>'
    '<circle cx="28" cy="28" r="7.5" fill="#F0643A" stroke="#14121F" stroke-width="1.8"/>'
    '<path d="M28 24.2V28l2.6 1.7" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>';
