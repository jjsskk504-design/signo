// Study cards show real sign photos only:
//   node tool/real_photo_cards.mjs
// 1. Adds the brand-store cards (NEW_CARDS) to their decks.
// 2. Points cards whose word is on a real photo already in the app at that
//    photo (REUSE): the card face crops to the card's own word.
// 3. Takes every card still without a real photo (no Commons credit) off
//    the study list, and deletes the pictures nothing uses any more
//    (the generated ones in assets/cards/).
// Run tool/apply_commons_cards.mjs after step 1 for the new photos; this
// script runs it itself. decks.json keeps the layout tool/build_content.mjs
// writes.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, rmSync, unlinkSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const decksPath = join(root, 'assets', 'content', 'decks.json');
const photosPath = join(root, 'assets', 'content', 'photos.json');

const L = ([en, ja, zh, vi, ko]) => ({ en, ja, zh, vi, ko });
const part = (ko, roman, gloss) => ({ ko, roman, gloss: L(gloss) });

/** Brand stores with their name on the sign: [deck, card]. */
export const NEW_CARDS = [
  ['services', {
    id: 'svc-daiso', photo: 'svc-daiso', textKo: '다이소', romanization: 'daiso', level: 1, style: 'shop', color: '0xFFE60012',
    meaning: L(['Daiso — a low-price store for household goods', 'ダイソー（生活用品の格安ショップ）', '大创（平价生活用品店）', 'Daiso — cửa hàng đồ gia dụng giá rẻ', '생활용품을 싸게 파는 가게']),
    breakdown: [part('다이소', 'daiso', ['Daiso (store name)', 'ダイソー（店名）', '大创（店名）', 'Daiso (tên cửa hàng)', '다이소 (가게 이름)'])],
    tip: L(['Most things cost 1,000–5,000 won: good for travel basics.', 'ほとんどの商品が1,000〜5,000ウォン。旅行の必需品に便利です。', '大部分商品 1,000～5,000 韩元，买旅行用品很方便。', 'Hầu hết hàng giá 1.000–5.000 won, tiện mua đồ du lịch.', '대부분 1,000~5,000원이라 여행 필수품을 사기 좋아요.']),
  }],
  ['services', {
    id: 'svc-starbucks', photo: 'svc-starbucks', textKo: '스타벅스', romanization: 'seutabeokseu', level: 1, style: 'shop', color: '0xFF00704A',
    meaning: L(['Starbucks (coffee shop)', 'スターバックス（カフェ）', '星巴克（咖啡店）', 'Starbucks (quán cà phê)', '스타벅스 (커피 전문점)']),
    breakdown: [part('스타벅스', 'seutabeokseu', ['Starbucks', 'スターバックス', '星巴克', 'Starbucks', '스타벅스 (가게 이름)'])],
    tip: L(['Foreign names are written in Hangul by sound: 스타벅스 = Starbucks, 커피 = coffee.', '外国の名前は音のままハングルで書きます：스타벅스 = スターバックス、커피 = コーヒー。', '外国名称按发音用韩文书写：스타벅스 = 星巴克，커피 = 咖啡。', 'Tên nước ngoài được viết bằng Hangul theo âm: 스타벅스 = Starbucks, 커피 = cà phê.', '외국 이름은 소리 나는 대로 한글로 써요: 스타벅스, 커피.']),
  }],
  ['food', {
    id: 'food-mcdonalds', photo: 'food-mcdonalds', textKo: '맥도날드', romanization: 'maekdonaldeu', level: 1, style: 'shop', color: '0xFFDA291C',
    meaning: L(["McDonald's (hamburgers)", 'マクドナルド（ハンバーガー）', '麦当劳（汉堡店）', "McDonald's (bánh mì kẹp)", '맥도날드 (햄버거 가게)']),
    breakdown: [part('맥도날드', 'maekdonaldeu', ["McDonald's", 'マクドナルド', '麦当劳', "McDonald's", '맥도날드 (가게 이름)'])],
    tip: L(['Many branches are open 24 hours: look for 24 OPEN or 24시간.', '24時間営業の店が多く、24 OPEN や 24시간 と書かれています。', '很多分店 24 小时营业，看 24 OPEN 或 24시간。', 'Nhiều chi nhánh mở 24 giờ: tìm chữ 24 OPEN hoặc 24시간.', '24시간 여는 곳이 많아요. 24 OPEN, 24시간을 찾아보세요.']),
  }],
  ['services', {
    id: 'svc-cu', photo: 'svc-cu', textKo: 'CU', romanization: 'CU', level: 1, style: 'shop', color: '0xFF652F8D',
    meaning: L(['CU — a convenience store chain (said 씨유, ssi-yu)', 'CU（コンビニチェーン、読み方は 씨유）', 'CU（便利店连锁，读作 씨유）', 'CU — chuỗi cửa hàng tiện lợi (đọc là 씨유)', '편의점 이름 (씨유라고 읽어요)']),
    breakdown: [part('CU', 'CU', ['CU (store name, said 씨유)', 'CU（店名、씨유）', 'CU（店名，读 씨유）', 'CU (tên cửa hàng, đọc 씨유)', '씨유 (편의점 이름)'])],
    tip: L(['CU, GS25 and 세븐일레븐 are all 편의점 (convenience stores).', 'CU、GS25、세븐일레븐 はどれも 편의점（コンビニ）です。', 'CU、GS25、세븐일레븐 都是 편의점（便利店）。', 'CU, GS25 và 세븐일레븐 đều là 편의점 (cửa hàng tiện lợi).', 'CU, GS25, 세븐일레븐은 모두 편의점이에요.']),
  }],
  ['services', {
    id: 'svc-gs25', photo: 'svc-gs25', textKo: 'GS25', romanization: 'GS25', level: 1, style: 'shop', color: '0xFF00A0E2',
    meaning: L(['GS25 — a convenience store chain (said 지에스이십오)', 'GS25（コンビニチェーン、読み方は 지에스이십오）', 'GS25（便利店连锁，读作 지에스이십오）', 'GS25 — chuỗi cửa hàng tiện lợi (đọc là 지에스이십오)', '편의점 이름 (지에스이십오라고 읽어요)']),
    breakdown: [part('GS25', 'GS25', ['GS25 (store name, said 지에스이십오)', 'GS25（店名、지에스이십오）', 'GS25（店名，读 지에스이십오）', 'GS25 (tên cửa hàng, đọc 지에스이십오)', '지에스이십오 (편의점 이름)'])],
    tip: L(['Convenience stores sell transit-card top-ups and have ATMs.', 'コンビニでは交通カードのチャージができ、ATMもあります。', '便利店可以给交通卡充值，也有 ATM。', 'Cửa hàng tiện lợi có nạp thẻ giao thông và máy ATM.', '편의점에서 교통카드 충전을 하고 ATM도 쓸 수 있어요.']),
  }],
  ['services', {
    id: 'svc-oliveyoung', photo: 'svc-oliveyoung', textKo: 'OLIVE YOUNG', romanization: 'OLIVE YOUNG', level: 1, style: 'shop', color: '0xFF9ACD32',
    meaning: L(['Olive Young — a health and beauty store (said 올리브영)', 'オリーブヤング（コスメ・ドラッグストア、読み方は 올리브영）', 'Olive Young（美妆健康店，读作 올리브영）', 'Olive Young — cửa hàng mỹ phẩm (đọc là 올리브영)', '화장품과 건강용품을 파는 가게 (올리브영)']),
    breakdown: [
      part('OLIVE', 'OLIVE', ['Olive (store name)', 'オリーブ（店名）', '橄榄（店名）', 'Olive (tên cửa hàng)', '올리브 (가게 이름)']),
      part('YOUNG', 'YOUNG', ['Young (store name)', 'ヤング（店名）', '年轻（店名）', 'Young (tên cửa hàng)', '영 (가게 이름)']),
    ],
    tip: L(['Big stores refund tax at once (즉시 환급) with your passport.', '大きな店ではパスポートでその場で免税（즉시 환급）できます。', '大型门店凭护照可当场退税（즉시 환급）。', 'Cửa hàng lớn hoàn thuế ngay (즉시 환급) khi có hộ chiếu.', '큰 매장은 여권이 있으면 바로 세금을 돌려줘요 (즉시 환급).']),
  }],
];

/** Cards whose word is on a real photo already in the app: card → photo. */
export const REUSE = {
  'food-sikdang': 'spot-jagalchi', // 2층 회식당
  'food-bibimbap': 'spot-insadong-gil', // 전주전통비빔밥, 돌솥비빔밥
  'menu-menyu': 'gimbap7', // 김밥메뉴
  'menu-jumun': 'menu-kioseukeu', // 주문은 여기서!
  'menu-gonggibap': 'gukbap', // 공기밥 1,000
  'menu-banchan': 'spot-gwangjang-alley', // 순희네 반찬전문
  'menu-baedal': 'gimbap7', // 원주 전지역 신속배달
  'transit-hwanseung': 'transit-garataneun', // 환승게이트
  'transit-bangmyeon': 'ex5', // 삼성동 방면
  'notice-annae': 'yak9', // 마스크판매 요일별 5부제 시행안내
  'pay-pumjeol': 'yak9', // 품절
  'svc-hwanjeon': 'spot-myeongdong-hwanjeon', // 대사관앞환전
  'svc-sijang': 'spot-tongin-gate', // 통인시장
  'med-chigwa': 'byeong5', // 치과병원
  'transit-ipgu': 'transit-jihacheol', // 지하철입구
};

// The layout tool/build_content.mjs writes: one header line per card.
export function writeDecks(json) {
  const lines = ['{', '  "version": 2,', '  "decks": ['];
  json.decks.forEach((d, di) => {
    lines.push('    {');
    lines.push(`      "id": ${JSON.stringify(d.id)}, "title": ${JSON.stringify(d.title)},`);
    lines.push(`      "category": ${JSON.stringify(d.category)}, "level": ${d.level}, "icon": ${JSON.stringify(d.icon)},`);
    lines.push('      "cards": [');
    d.cards.forEach((c, ci) => {
      const { meaning, breakdown, tip, ...head } = c;
      const headText = JSON.stringify(head).slice(1, -1).replace(/","/g, '", "').replace(/,"/g, ', "').replace(/":/g, '": ');
      lines.push('        {');
      lines.push(`          ${headText},`);
      lines.push(`          "meaning": ${JSON.stringify(meaning)},`);
      lines.push('          "breakdown": [');
      breakdown.forEach((m, mi) => lines.push(`            ${JSON.stringify(m)}${mi < breakdown.length - 1 ? ',' : ''}`));
      lines.push(`          ]${tip ? ',' : ''}`);
      if (tip) lines.push(`          "tip": ${JSON.stringify(tip)}`);
      lines.push(`        }${ci < d.cards.length - 1 ? ',' : ''}`);
    });
    lines.push('      ]');
    lines.push(`    }${di < json.decks.length - 1 ? ',' : ''}`);
  });
  lines.push('  ]', '}', '');
  writeFileSync(decksPath, lines.join('\n'));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  // 1. New cards, once.
  const decks = JSON.parse(readFileSync(decksPath, 'utf8'));
  for (const [deckId, card] of NEW_CARDS) {
    const deck = decks.decks.find((d) => d.id === deckId);
    if (!deck.cards.some((c) => c.id === card.id)) deck.cards.push(card);
  }
  writeDecks(decks);
  // The new photos and their areas (tool/content/commons_cards.mjs).
  execFileSync(process.execPath, [join(root, 'tool', 'apply_commons_cards.mjs')], { stdio: 'inherit' });

  // 2. Words already on a real photo.
  const photos = JSON.parse(readFileSync(photosPath, 'utf8'));
  const after = JSON.parse(readFileSync(decksPath, 'utf8'));
  for (const d of after.decks) {
    for (const c of d.cards) {
      const to = REUSE[c.id];
      if (!to) continue;
      if (!photos.photos[to]?.credit) throw new Error(`${c.id}: ${to} is not a real photo`);
      const word = c.textKo.replace(/\s/g, '');
      if (!photos.photos[to].areas.some((a) => a.text?.replace(/\s/g, '').includes(word))) throw new Error(`${c.id}: ${to} doesn't show ${c.textKo}`);
      c.photo = to;
    }
  }

  // 3. Off the study list: cards with no real photo.
  const removed = [];
  for (const d of after.decks) {
    d.cards = d.cards.filter((c) => {
      const real = !!photos.photos[c.photo]?.credit;
      if (!real) removed.push(c.id);
      return real;
    });
  }
  writeDecks(after);
  const used = new Set(after.decks.flatMap((d) => d.cards.map((c) => c.photo)));
  for (const [key, p] of Object.entries(photos.photos)) {
    if (used.has(key) || p.credit) continue;
    delete photos.photos[key];
    if (p.asset.startsWith('assets/cards/') && existsSync(join(root, p.asset))) unlinkSync(join(root, p.asset));
  }
  writeFileSync(photosPath, JSON.stringify(photos, null, 1) + '\n');
  const cardsDir = join(root, 'assets', 'cards');
  if (existsSync(cardsDir)) rmSync(cardsDir, { recursive: true });
  const total = after.decks.reduce((n, d) => n + d.cards.length, 0);
  console.log(`${total} cards with real photos; ${removed.length} taken off the study list: ${removed.join(', ')}`);
}
