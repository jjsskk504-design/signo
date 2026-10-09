// Study-card pictures supplied for the app (not from Wikimedia Commons, so
// they carry no credit), with every readable line and symbol marked for
// photo analysis. Boxes are [left, top, width, height] in pixels of the
// picture. Read by tool/build_photo_content.mjs, which adds them to
// assets/content/photos.json and links each card to its picture. The other
// decks' pictures are in card_photos_streets.mjs.

import { MORE_PHOTOS, MORE_TR } from './card_photos_streets.mjs';

// [en, ja, zh, vi] (+ ko for text that isn't Korean)
const TR = {
  '갈아타는 곳': ['Transfer (to another line)', '乗り換え', '换乘处', 'Nơi chuyển tuyến'],
  'Transfer 換乗 のりかえ': ['Transfer', '乗り換え', '换乘', 'Chuyển tuyến', '갈아타는 곳'],
  '공항': ['Airport', '空港', '机场', 'Sân bay'],
  'Airport 空港 空港': ['Airport', '空港', '机场', 'Sân bay', '공항'],
  '11:05 도쿄': ['11:05 Tokyo', '11:05 東京', '11:05 东京', '11:05 Tokyo'],
  '11:10 오사카': ['11:10 Osaka', '11:10 大阪', '11:10 大阪', '11:10 Osaka'],
  '11:20 후쿠오카': ['11:20 Fukuoka', '11:20 福岡', '11:20 福冈', '11:20 Fukuoka'],
  '11:30 홍콩': ['11:30 Hong Kong', '11:30 香港', '11:30 香港', '11:30 Hồng Kông'],
  '11:40 타이베이': ['11:40 Taipei', '11:40 台北', '11:40 台北', '11:40 Đài Bắc'],
  '12:00 상하이': ['12:00 Shanghai', '12:00 上海', '12:00 上海', '12:00 Thượng Hải'],
  '12:10 싱가포르': ['12:10 Singapore', '12:10 シンガポール', '12:10 新加坡', '12:10 Singapore'],
  '교통카드': ['Transit card (T-money)', '交通カード', '交通卡', 'Thẻ giao thông'],
  '급행': ['Express (skips some stations)', '急行', '快车', 'Tàu nhanh'],
  '노약자석': ['Priority seats', '優先席', '老弱病残专座', 'Ghế ưu tiên'],
  '노약자, 임산부, 장애인을 위해 양보해 주세요': [
    'Please give these seats to older people, pregnant women and people with disabilities.',
    '高齢者・妊婦・障がい者に席をお譲りください。',
    '请为老人、孕妇和残障人士让座。',
    'Xin nhường ghế cho người già, phụ nữ mang thai và người khuyết tật.'],
  '막차': ['Last train', '終電', '末班车', 'Chuyến tàu cuối'],
  '종착역 방면': ['Toward the end of the line', '終着駅方面', '开往终点站', 'Hướng ga cuối'],
  '매표소': ['Ticket office', 'きっぷ売り場', '售票处', 'Quầy bán vé'],
  'Ticket Office 售票处 きっぷうりば': ['Ticket office', 'きっぷ売り場', '售票处', 'Quầy bán vé', '매표소'],
  '승차권 발매기': ['Ticket machine', '乗車券発売機', '售票机', 'Máy bán vé'],
  '교통카드 충전기': ['Transit card top-up machine', '交通カードチャージ機', '交通卡充值机', 'Máy nạp tiền thẻ giao thông'],
  '방면': ['Toward (direction)', '方面', '方向', 'Hướng'],
  'To': ['To (toward)', '方面', '方向', 'Hướng', '방면'],
  '성수·잠실 방면': ['Toward Seongsu and Jamsil', 'ソンス・チャムシル方面', '往圣水、蚕室方向', 'Hướng Seongsu · Jamsil'],
  '여의도·마포 방면': ['Toward Yeouido and Mapo', 'ヨイド・マポ方面', '往汝矣岛、麻浦方向', 'Hướng Yeouido · Mapo'],
  '버스 정류장': ['Bus stop', 'バス停', '公交车站', 'Trạm xe buýt'],
  '271 강남역': ['Bus 271 to Gangnam Station', 'バス271 江南駅行き', '271路 开往江南站', 'Xe buýt 271 đi ga Gangnam'],
  '역': ['Station', '駅', '站', 'Ga'],
  '홍대입구역': ['Hongik University Station', '弘大入口駅', '弘大入口站', 'Ga Đại học Hongik'],
  'Hongik Univ. Station': ['Hongik Univ. Station', '弘大入口駅', '弘大入口站', 'Ga Đại học Hongik', '홍대입구역'],
  '弘大入口駅': ['Hongik Univ. Station', '弘大入口駅', '弘大入口站', 'Ga Đại học Hongik', '홍대입구역'],
  '일방통행': ['One way', '一方通行', '单行道', 'Đường một chiều'],
  '임산부 배려석': ['Seat for pregnant women', '妊婦優先席', '孕妇专座', 'Ghế dành cho phụ nữ mang thai'],
  '입구': ['Entrance', '入口', '入口', 'Lối vào'],
  'Entrance': ['Entrance', '入口', '入口', 'Lối vào', '입구'],
  '지하철': ['Subway', '地下鉄', '地铁', 'Tàu điện ngầm'],
  '택시': ['Taxi', 'タクシー', '出租车', 'Taxi'],
  '환승': ['Transfer', '乗り換え', '换乘', 'Chuyển tuyến'],
  'Transfer': ['Transfer', '乗り換え', '换乘', 'Chuyển tuyến', '환승'],
  '횡단보도': ['Crosswalk', '横断歩道', '人行横道', 'Vạch qua đường'],
};

export const CARD_TR = {
  ...Object.fromEntries(Object.entries(TR).map(([t, [en, ja, zh, vi, ko]]) => [t, { en, ja, zh, vi, ...(ko ? { ko } : {}) }])),
  ...MORE_TR,
};

// Symbols: { en, ja, zh, vi, ko }
const S = (en, ja, zh, vi, ko) => ({ en, ja, zh, vi, ko });
const line2 = S('Line 2 (green): the subway line number', '2号線(緑):地下鉄の路線番号', '2号线(绿色):地铁线路编号', 'Tuyến 2 (xanh lá): số tuyến tàu điện ngầm', '2호선(초록): 지하철 노선 번호');
const line5 = S('Line 5 (purple): the subway line number', '5号線(紫):地下鉄の路線番号', '5号线(紫色):地铁线路编号', 'Tuyến 5 (tím): số tuyến tàu điện ngầm', '5호선(보라): 지하철 노선 번호');
const ahead = S('Arrow: go straight ahead', '矢印:まっすぐ進む', '箭头:直行', 'Mũi tên: đi thẳng', '화살표: 앞으로 직진');
const left = S('Arrow: go left', '矢印:左へ', '箭头:向左走', 'Mũi tên: đi sang trái', '화살표: 왼쪽으로');
const bus = S('Bus symbol', 'バスのマーク', '公交车标志', 'Biểu tượng xe buýt', '버스 표시');

const t = (text, l, top, w, h) => ({ t: text, b: [l, top, w, h] });
const sym = (meaning, l, top, w, h) => ({ sym: meaning, b: [l, top, w, h] });

const TRANSIT_PHOTOS = {
  'transit-garataneun': [
    sym(ahead, 16, 56, 50, 62), sym(line2, 82, 64, 48, 48), sym(line5, 138, 64, 48, 48),
    t('갈아타는 곳', 200, 68, 140, 34), t('Transfer 換乗 のりかえ', 202, 104, 160, 20),
  ],
  'transit-gonghang': [
    sym(S('Airplane symbol: airport', '飛行機マーク:空港', '飞机标志:机场', 'Biểu tượng máy bay: sân bay', '비행기 표시: 공항'), 22, 28, 68, 70),
    t('공항', 100, 36, 70, 40), t('Airport 空港 空港', 102, 80, 128, 22),
    t('11:05 도쿄', 258, 54, 92, 18), t('11:10 오사카', 258, 72, 92, 18), t('11:20 후쿠오카', 258, 90, 92, 18),
    t('11:30 홍콩', 258, 108, 92, 18), t('11:40 타이베이', 258, 126, 92, 18), t('12:00 상하이', 258, 144, 92, 18),
    t('12:10 싱가포르', 258, 162, 92, 18),
  ],
  'transit-gyotongkadeu': [
    sym(bus, 80, 74, 44, 50), t('교통카드', 136, 78, 104, 34),
    sym(S('Card reader: tap your transit card here', 'カードリーダー:交通カードをここにタッチ', '读卡器:在这里刷交通卡', 'Đầu đọc thẻ: chạm thẻ giao thông vào đây', '카드 단말기: 교통카드를 여기에 대세요'), 146, 178, 130, 46),
  ],
  'transit-geuphaeng': [t('급행', 176, 68, 72, 28), t('3120', 206, 196, 36, 16)],
  'transit-noyakjaseok': [
    sym(S('Symbols: older people, injured people and wheelchair users', 'マーク:高齢者・けが人・車いす利用者', '标志:老人、伤者和轮椅使用者', 'Biểu tượng: người già, người bị thương, người dùng xe lăn', '표시: 노인, 다친 사람, 휠체어 이용자'), 78, 48, 102, 60),
    t('노약자석', 188, 52, 100, 38), t('노약자, 임산부, 장애인을 위해 양보해 주세요', 188, 94, 148, 14),
  ],
  'transit-makcha': [t('막차', 80, 88, 70, 38), t('종착역 방면', 160, 94, 78, 22), t('23:58', 252, 90, 92, 34)],
  'transit-maepyoso': [
    sym(bus, 76, 16, 46, 58), t('매표소', 142, 20, 100, 38), t('Ticket Office 售票处 きっぷうりば', 142, 60, 194, 22),
    t('승차권 발매기', 56, 110, 88, 22), t('교통카드 충전기', 200, 112, 92, 22),
  ],
  'transit-bangmyeon': [
    sym(left, 22, 38, 48, 46), t('방면', 78, 38, 52, 32), t('To', 84, 74, 20, 18),
    sym(line2, 174, 40, 34, 34), t('성수·잠실 방면', 220, 44, 126, 24),
    sym(line5, 174, 82, 34, 34), t('여의도·마포 방면', 220, 86, 134, 24),
  ],
  'transit-jeongnyujang': [sym(bus, 66, 18, 44, 44), t('버스 정류장', 52, 70, 74, 64), t('271 강남역', 270, 80, 92, 18)],
  'transit-yeok': [
    sym(line2, 80, 64, 34, 34), t('역', 124, 64, 30, 40), t('홍대입구역', 172, 68, 92, 22),
    t('Hongik Univ. Station', 172, 92, 116, 20), t('弘大入口駅', 296, 98, 54, 16),
  ],
  'transit-ilbangtonghaeng': [
    sym(S('Arrow: traffic goes this way only', '矢印:この方向のみ通行', '箭头:只能朝这个方向行驶', 'Mũi tên: chỉ được đi theo hướng này', '화살표: 이 방향으로만 통행'), 180, 46, 56, 96),
    t('일방통행', 150, 146, 106, 36),
  ],
  'transit-imsanbu': [
    sym(S('Pregnant woman symbol', '妊婦のマーク', '孕妇标志', 'Biểu tượng phụ nữ mang thai', '임산부 표시'), 142, 46, 46, 84),
    t('임산부 배려석', 196, 46, 78, 70),
  ],
  'transit-ipgu': [
    sym(S('Entrance symbol', '入口のマーク', '入口标志', 'Biểu tượng lối vào', '입구 표시'), 80, 92, 30, 42),
    t('입구', 118, 96, 46, 26), t('Entrance', 120, 126, 42, 16),
  ],
  'transit-jihacheol': [t('지하철', 88, 42, 64, 26), t('2907', 94, 158, 34, 16)],
  'transit-taeksi': [t('택시', 96, 78, 62, 22)],
  'transit-hwanseung': [
    sym(ahead, 32, 42, 44, 52), t('환승', 112, 38, 58, 30), t('Transfer', 114, 74, 56, 16), t('갈아타는 곳', 114, 92, 62, 16),
    sym(line2, 214, 58, 36, 36), sym(line5, 254, 58, 36, 36),
  ],
  'transit-hoengdanbodo': [
    sym(S('Crosswalk symbol: people crossing', '横断歩道のマーク', '人行横道标志', 'Biểu tượng vạch qua đường', '횡단보도 표시'), 108, 44, 40, 42),
    t('횡단보도', 156, 42, 96, 36),
  ],
};

export const CARD_PHOTOS = { ...TRANSIT_PHOTOS, ...MORE_PHOTOS };

/** The deck folder of a card id: transit-…, food-…, svc-… and so on. */
const DECK_DIR = { transit: 'transit', food: 'food', menu: 'menu', notice: 'notices', pay: 'pay', svc: 'services', med: 'medical', trv: 'travel' };
export const cardPhotoFile = id => `assets/cards/${DECK_DIR[id.split('-')[0]]}/${id}.jpg`;
