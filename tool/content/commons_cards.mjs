// Real sign photos from Wikimedia Commons (free licences, found with the
// Commons API and checked by eye) that replace a study card's generated
// picture. Each photo shows the card's own sign text. Boxes are
// [left, top, width, height] as shares of the picture. Applied by
// tool/apply_commons_cards.mjs.

const t = (text, tr, box) => ({ text, tr, box });
const s = (symbol, box) => ({ symbol, box });
// [en, ja, zh, vi] (+ ko for text that isn't Korean)
const tr = ([en, ja, zh, vi, ko]) => ({ en, ja, zh, vi, ...(ko ? { ko } : {}) });

export const COMMONS_CARDS = {
  'menu-kioseukeu': {
    credit: ['CGV 매점 키오스크(인천점) 2025.jpg', 'Narubaru7', 'CC BY 4.0', 'https://creativecommons.org/licenses/by/4.0', 'https://commons.wikimedia.org/wiki/File:CGV_%EB%A7%A4%EC%A0%90_%ED%82%A4%EC%98%A4%EC%8A%A4%ED%81%AC(%EC%9D%B8%EC%B2%9C%EC%A0%90)_2025.jpg'],
    areas: [
      t('키오스크', null, [0.622, 0.393, 0.271, 0.043]),
      t('매점 전용', tr(['Snack bar only', '売店専用', '小卖部专用', 'Chỉ dành cho quầy đồ ăn']), [0.636, 0.37, 0.178, 0.025]),
      t('키오스크', null, [0.071, 0.423, 0.173, 0.032]),
      t('매점 전용', tr(['Snack bar only', '売店専用', '小卖部专用', 'Chỉ dành cho quầy đồ ăn']), [0.093, 0.405, 0.116, 0.02]),
      t('주문은 여기서!', tr(['Order here!', 'ご注文はこちらで！', '在这里点餐！', 'Gọi món ở đây!']), [0.271, 0.403, 0.08, 0.032]),
      t('키오스크와 패스트오더에서 지금 주문하세요!', tr(['Order now at the kiosk or with Fast Order!', 'キオスクとファストオーダーで今すぐ注文！', '现在就用自助机或快速点单下单吧！', 'Hãy gọi món ngay tại kiosk hoặc Fast Order!']), [0.258, 0.225, 0.391, 0.065]),
    ],
  },
  'transit-garataneun': {
    credit: ['Pangyo Station Gyeonggang Transfor.jpg', 'Vitzro2011', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:Pangyo_Station_Gyeonggang_Transfor.jpg'],
    areas: [
      t('갈아타는 곳', null, [0.374, 0.238, 0.12, 0.043]),
      t('Transfer 換乘 のりかえ', tr(['Transfer', '乗り換え', '换乘', 'Chuyển tuyến', '갈아타는 곳 (영어·중국어·일본어 안내)']), [0.379, 0.285, 0.11, 0.024]),
      t('이매 여주', tr(['Imae, Yeoju (stations)', 'イメ・ヨジュ（駅名）', '二梅、骊州（站名）', 'Imae, Yeoju (tên ga)']), [0.174, 0.258, 0.092, 0.047]),
      t('여주 이매', tr(['Yeoju, Imae (stations)', 'ヨジュ・イメ（駅名）', '骊州、二梅（站名）', 'Yeoju, Imae (tên ga)']), [0.615, 0.219, 0.115, 0.039]),
      t('경강선', tr(['Gyeonggang Line', '京江線', '京江线', 'Tuyến Gyeonggang']), [0.129, 0.275, 0.036, 0.061]),
      t('여기는 경강선 환승게이트입니다', tr(['This is the Gyeonggang Line transfer gate', 'ここは京江線の乗り換え改札です', '这里是京江线换乘闸机', 'Đây là cổng chuyển tuyến Gyeonggang']), [0.235, 0.5, 0.045, 0.09]),
    ],
  },
  'menu-gyesan': {
    credit: ['2020-03-27 12.03.39 경기광주휴게소 광주방향 식당 계산하는 곳.jpg', 'Choi Kwang-mo', 'CC0', 'http://creativecommons.org/publicdomain/zero/1.0/deed.en', 'https://commons.wikimedia.org/wiki/File:2020-03-27_12.03.39_%EA%B2%BD%EA%B8%B0%EA%B4%91%EC%A3%BC%ED%9C%B4%EA%B2%8C%EC%86%8C_%EA%B4%91%EC%A3%BC%EB%B0%A9%ED%96%A5_%EC%8B%9D%EB%8B%B9_%EA%B3%84%EC%82%B0%ED%95%98%EB%8A%94_%EA%B3%B3.jpg'],
    areas: [
      t('계산하는 곳', tr(['Where to pay (cashier)', 'お会計をする所', '结账处', 'Nơi thanh toán']), [0.396, 0.052, 0.145, 0.097]),
      s({ en: 'Won sign: Korean money', ja: 'ウォン記号：韓国のお金', zh: '韩元符号：韩国货币', vi: 'Ký hiệu Won: tiền Hàn Quốc', ko: '원 기호: 한국 돈' }, [0.341, 0.052, 0.047, 0.045]),
      t('Cashier', tr(['Cashier', 'レジ', '收银台', 'Quầy thu ngân', '계산대']), [0.554, 0.118, 0.045, 0.038]),
      t('판매되는 모든 음식은 포장되지 않습니다.', tr(['None of the food sold here can be taken away.', '販売する料理はすべて持ち帰りできません。', '所售食品均不能打包。', 'Tất cả món bán ở đây đều không mang đi được.']), [0.227, 0.438, 0.167, 0.024]),
      t('광주휴게소 영업시간 안내', tr(['Gwangju rest area opening hours', '光州サービスエリアの営業時間案内', '广州服务区营业时间说明', 'Giờ mở cửa trạm dừng Gwangju']), [0.305, 0.622, 0.105, 0.02]),
    ],
  },
  'svc-budongsan': {
    credit: ['과천시 술집 좋은세상20150112041.jpg', '최광모', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:%EA%B3%BC%EC%B2%9C%EC%8B%9C_%EC%88%A0%EC%A7%91_%EC%A2%8B%EC%9D%80%EC%84%B8%EC%83%8120150112041.jpg'],
    areas: [
      t('아라부동산', tr(['Ara Real Estate', 'アラ不動産', '阿拉房地产', 'Bất động sản Ara']), [0.174, 0.434, 0.065, 0.352]),
      t('좋은세상', tr(['Good World (the bar\'s name)', '良い世の中（店名）', '美好世界（店名）', 'Thế giới tốt đẹp (tên quán)']), [0.531, 0.137, 0.229, 0.121]),
      t('산오징어 산낙지 봄 쭈꾸미 가을 전어회, 구이 겨울 과메기', tr(['Live squid, live octopus; spring: webfoot octopus; autumn: gizzard shad raw or grilled; winter: half-dried saury', '活イカ・活ダコ、春はイイダコ、秋はコノシロの刺身・焼き、冬はクァメギ', '活鱿鱼、活章鱼；春季短蛸；秋季小海鱼（전어）生鱼片、烤鱼；冬季半干秋刀鱼', 'Mực sống, bạch tuộc sống; xuân: bạch tuộc nhỏ; thu: cá mòi sống, nướng; đông: cá thu đao khô']), [0.276, 0.113, 0.24, 0.156]),
      t('숙취해소 홍합탕', tr(['Mussel soup for hangovers', '二日酔いに効くムール貝スープ', '解酒青口汤', 'Canh vẹm giải rượu']), [0.849, 0.469, 0.083, 0.078]),
      t('겨울의 별미 양미리구이', tr(['A winter treat: grilled sand lance', '冬の味覚 イカナゴ焼き', '冬季美味：烤玉筋鱼', 'Món ngon mùa đông: cá cát nướng']), [0.852, 0.551, 0.086, 0.074]),
    ],
  },
  'trv-hwanyeonghamnida': {
    credit: ['20231226 춘천중앙시장 다른 입구.jpg', 'YellowTurtle9', 'CC BY 4.0', 'https://creativecommons.org/licenses/by/4.0', 'https://commons.wikimedia.org/wiki/File:20231226_%EC%B6%98%EC%B2%9C%EC%A4%91%EC%95%99%EC%8B%9C%EC%9E%A5_%EB%8B%A4%EB%A5%B8_%EC%9E%85%EA%B5%AC.jpg'],
    areas: [
      t('춘천에 오신것을 환영합니다', tr(['Welcome to Chuncheon', '春川へようこそ', '欢迎来到春川', 'Chào mừng đến Chuncheon']), [0.169, 0.367, 0.636, 0.052]),
      t('호반의 도시', tr(['City of lakes', '湖畔の街', '湖畔之城', 'Thành phố hồ']), [0.185, 0.333, 0.242, 0.034]),
      t('춘천중앙시장', tr(['Chuncheon Jungang Market', '春川中央市場', '春川中央市场', 'Chợ Jungang Chuncheon']), [0.128, 0.151, 0.716, 0.133]),
      t('WELCOM TO CHUN CHEON JOONGANG MARKET', tr(['Welcome to Chuncheon Jungang Market', '春川中央市場へようこそ', '欢迎来到春川中央市场', 'Chào mừng đến chợ Jungang Chuncheon', '춘천중앙시장에 오신 것을 환영합니다']), [0.164, 0.43, 0.664, 0.073]),
    ],
  },
  'svc-ucheguk': {
    credit: ['인천학익동 우체국 간판 2024.jpg', 'Narubaru7', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:%EC%9D%B8%EC%B2%9C%ED%95%99%EC%9D%B5%EB%8F%99_%EC%9A%B0%EC%B2%B4%EA%B5%AD_%EA%B0%84%ED%8C%90_2024.jpg'],
    areas: [
      t('우체국', null, [0.685, 0.517, 0.055, 0.181]),
      t('KOREA POST', tr(['Korea Post', '韓国郵政', '韩国邮政', 'Bưu chính Hàn Quốc', '우체국 (우정사업본부)']), [0.669, 0.375, 0.063, 0.049]),
    ],
  },
  'trv-gwangwanganaeso': {
    credit: ['강화군 외포리 관광안내소 - panoramio.jpg', '박천웅', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:%EA%B0%95%ED%99%94%EA%B5%B0_%EC%99%B8%ED%8F%AC%EB%A6%AC_%EA%B4%80%EA%B4%91%EC%95%88%EB%82%B4%EC%86%8C_-_panoramio.jpg'],
    areas: [
      t('관광안내소', null, [0.459, 0.2, 0.153, 0.044]),
      s({ en: 'i: information', ja: 'i：インフォメーション', zh: 'i：咨询', vi: 'i: thông tin', ko: 'i: 안내' }, [0.407, 0.205, 0.042, 0.063]),
      t('TOURIST INFORMATION', tr(['Tourist information', '観光案内', '旅游咨询', 'Thông tin du lịch', '관광 안내']), [0.461, 0.247, 0.151, 0.019]),
      t('觀光案內', tr(['Tourist information', '観光案内', '旅游咨询', 'Thông tin du lịch', '관광 안내 (한자 표기)']), [0.482, 0.273, 0.114, 0.031]),
      t('외포리 선착장', tr(['Oepo-ri ferry pier', '外浦里船着場', '外浦里码头', 'Bến tàu Oepo-ri']), [0.225, 0.288, 0.101, 0.026]),
      t('인천광역시', tr(['Incheon Metropolitan City', '仁川広域市', '仁川广域市', 'Thành phố Incheon']), [0.719, 0.288, 0.085, 0.024]),
    ],
  },
  'trv-gyedan': {
    credit: ['40계단 문화관광테마거리 표지판.JPG', 'HappyMidnight', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:40%EA%B3%84%EB%8B%A8_%EB%AC%B8%ED%99%94%EA%B4%80%EA%B4%91%ED%85%8C%EB%A7%88%EA%B1%B0%EB%A6%AC_%ED%91%9C%EC%A7%80%ED%8C%90.JPG'],
    areas: [
      t('40계단 문화관광 테마거리', tr(['40 Steps cultural tourism theme street', '40階段文化観光テーマ通り', '40台阶文化观光主题街', 'Phố chủ đề văn hóa du lịch 40 bậc thang']), [0.112, 0.028, 0.849, 0.163]),
      t('40 Gyedan Cultural Tourist Theme Street', tr(['40 Steps cultural tourism theme street', '40階段文化観光テーマ通り', '40台阶文化观光主题街', 'Phố chủ đề văn hóa du lịch 40 bậc thang', '40계단 문화관광 테마거리']), [0.24, 0.179, 0.58, 0.07]),
      t('40階段文化観光テーマ通り', tr(['40 Steps cultural tourism theme street', '40階段文化観光テーマ通り', '40台阶文化观光主题街', 'Phố chủ đề văn hóa du lịch 40 bậc thang', '40계단 문화관광 테마거리']), [0.301, 0.247, 0.17, 0.034]),
    ],
  },
  'trv-eoseooseyo': {
    credit: ['Welcome to Japan 2016 (25900053476).jpg', 'Ömer Serdar Ören', 'CC0', 'http://creativecommons.org/publicdomain/zero/1.0/deed.en', 'https://commons.wikimedia.org/wiki/File:Welcome_to_Japan_2016_(25900053476).jpg'],
    areas: [
      t('어서오세요', null, [0.721, 0.499, 0.091, 0.035]),
      t('Welcome to Japan', tr(['Welcome to Japan', 'ようこそ日本へ', '欢迎来到日本', 'Chào mừng đến Nhật Bản', '일본에 오신 것을 환영합니다']), [0.333, 0.073, 0.55, 0.312]),
      t('歡迎', tr(['Welcome', 'ようこそ', '欢迎', 'Chào mừng', '환영합니다']), [0.471, 0.503, 0.055, 0.035]),
      t('Chào mừng', tr(['Welcome', 'ようこそ', '欢迎', 'Chào mừng', '환영합니다 (베트남어)']), [0.836, 0.552, 0.096, 0.035]),
    ],
  },
  'notice-gongsajung': {
    credit: ['서원역 (공사중).jpg', 'Kth696586', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:%EC%84%9C%EC%9B%90%EC%97%AD_(%EA%B3%B5%EC%82%AC%EC%A4%91).jpg'],
    areas: [
      t('전방보도 공사중', tr(['Sidewalk ahead under construction', 'この先歩道工事中', '前方人行道施工中', 'Vỉa hè phía trước đang thi công']), [0.369, 0.767, 0.087, 0.039]),
      t('보행통로', tr(['Walkway', '歩行者通路', '人行通道', 'Lối đi bộ']), [0.37, 0.649, 0.089, 0.038]),
      s({ en: 'Arrow: go right', ja: '矢印：右へ', zh: '箭头：向右', vi: 'Mũi tên: đi sang phải', ko: '화살표: 오른쪽으로' }, [0.388, 0.71, 0.05, 0.035]),
      t('통행에 불편을 드려 대단히 죄송합니다.', tr(['We are very sorry for the inconvenience.', '通行にご不便をおかけし大変申し訳ありません。', '给通行带来不便，深表歉意。', 'Rất xin lỗi vì sự bất tiện khi đi lại.']), [0.365, 0.83, 0.094, 0.049]),
      t('출입금지', tr(['No entry', '立入禁止', '禁止入内', 'Cấm vào']), [0.539, 0.653, 0.026, 0.017]),
    ],
  },
  'pay-hwanbul': {
    credit: ['센트럴 매표소.jpg', '바리반디', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:%EC%84%BC%ED%8A%B8%EB%9F%B4_%EB%A7%A4%ED%91%9C%EC%86%8C.jpg'],
    areas: [
      t('환불 (還拂) Refund', null, [0.693, 0.392, 0.12, 0.035]),
      t('안내방송 (案內放送)', tr(['Announcements desk', '案内放送', '广播服务', 'Quầy phát thanh thông báo']), [0.828, 0.389, 0.156, 0.031]),
      t('심야매표 (深夜賣票)', tr(['Late-night tickets', '深夜券売', '深夜售票', 'Bán vé đêm khuya']), [0.471, 0.413, 0.099, 0.024]),
      t('심야매표 (深夜賣票)', tr(['Late-night tickets', '深夜券売', '深夜售票', 'Bán vé đêm khuya']), [0.371, 0.419, 0.09, 0.024]),
      t('예매소 (豫賣所)', tr(['Advance tickets', '前売り所', '预售处', 'Quầy bán vé trước']), [0.292, 0.424, 0.073, 0.026]),
      t('무인 발권기', tr(['Self-service ticket machines', '無人発券機', '自助售票机', 'Máy bán vé tự động']), [0.591, 0.014, 0.086, 0.035]),
      t('신용카드 전용', tr(['Credit cards only', 'クレジットカード専用', '仅限信用卡', 'Chỉ thẻ tín dụng']), [0.596, 0.138, 0.076, 0.026]),
    ],
  },
  'svc-eunhaeng': {
    credit: ['Kookmin Bank Sanbon Intersection Branch 20240722.jpg', 'LandAndTree', 'CC0', 'http://creativecommons.org/publicdomain/zero/1.0/deed.en', 'https://commons.wikimedia.org/wiki/File:Kookmin_Bank_Sanbon_Intersection_Branch_20240722.jpg'],
    areas: [
      t('KB 국민은행', tr(['KB Kookmin Bank', 'KB国民銀行', 'KB国民银行', 'Ngân hàng KB Kookmin']), [0.367, 0.193, 0.324, 0.073]),
      t('산본사거리', tr(['Sanbon crossroads (the branch name)', '山本交差点（支店名）', '山本十字路口（分行名）', 'Ngã tư Sanbon (tên chi nhánh)']), [0.734, 0.224, 0.086, 0.028]),
    ],
  },
  'svc-mateu': {
    credit: ['롯데마트 월드점.jpg', 'Pectus Solentis', 'CC BY-SA 2.0 kr', 'https://creativecommons.org/licenses/by-sa/2.0/kr/deed.en', 'https://commons.wikimedia.org/wiki/File:%EB%A1%AF%EB%8D%B0%EB%A7%88%ED%8A%B8_%EC%9B%94%EB%93%9C%EC%A0%90.jpg'],
    areas: [
      t('롯데마트', tr(['Lotte Mart (a supermarket)', 'ロッテマート（スーパー）', '乐天玛特（超市）', 'Lotte Mart (siêu thị)']), [0.178, 0.224, 0.342, 0.099]),
      t('세계 최대 장난감 세상', tr(["The world's biggest world of toys", '世界最大のおもちゃの世界', '世界最大的玩具世界', 'Thế giới đồ chơi lớn nhất thế giới']), [0.664, 0.26, 0.121, 0.019]),
      t('Toys R Us', tr(['Toys "R" Us (a toy shop)', 'トイザらス（おもちゃ店）', '玩具反斗城（玩具店）', 'Toys "R" Us (cửa hàng đồ chơi)', '토이저러스 (장난감 가게)']), [0.647, 0.292, 0.156, 0.052]),
    ],
  },
  'trv-geseuteuhauseu': {
    credit: ['게스트하우스.jpg', 'Hippietrail', 'CC0', 'http://creativecommons.org/publicdomain/zero/1.0/deed.en', 'https://commons.wikimedia.org/wiki/File:%EA%B2%8C%EC%8A%A4%ED%8A%B8%ED%95%98%EC%9A%B0%EC%8A%A4.jpg'],
    areas: [t('게스트하우스', null, [0.137, 0.087, 0.73, 0.857])],
  },
  'pay-myeonse': {
    credit: ['Lotte Duty Free shop at the Incheon International Airport 1.jpg', 'Vuong Tri Binh', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:Lotte_Duty_Free_shop_at_the_Incheon_International_Airport_1.jpg'],
    areas: [
      t('LOTTE DUTY FREE', tr(['Lotte Duty Free', 'ロッテ免税店', '乐天免税店', 'Lotte miễn thuế', '롯데 면세점']), [0.324, 0.34, 0.129, 0.181]),
      t('롯데면세점', tr(['Lotte Duty Free shop', 'ロッテ免税店', '乐天免税店', 'Cửa hàng miễn thuế Lotte']), [0.512, 0.424, 0.285, 0.139]),
    ],
  },
  'notice-geumyeon': {
    credit: ['20150208금연건물 안내표지(과천고등학교).jpg', '최광모', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:20150208%EA%B8%88%EC%97%B0%EA%B1%B4%EB%AC%BC_%EC%95%88%EB%82%B4%ED%91%9C%EC%A7%80(%EA%B3%BC%EC%B2%9C%EA%B3%A0%EB%93%B1%ED%95%99%EA%B5%90).jpg'],
    areas: [
      s({ en: 'No-smoking symbol', ja: '禁煙マーク', zh: '禁烟标志', vi: 'Biểu tượng cấm hút thuốc', ko: '금연 표시' }, [0.475, 0.395, 0.094, 0.063]),
      t('금연건물', tr(['No-smoking building', '禁煙の建物', '禁烟建筑', 'Tòa nhà cấm hút thuốc']), [0.34, 0.52, 0.293, 0.047]),
      t('과천고등학교장', tr(['Principal of Gwacheon High School', '果川高等学校長', '果川高中校长', 'Hiệu trưởng trường THPT Gwacheon']), [0.381, 0.811, 0.211, 0.019]),
    ],
  },
  'notice-juui': {
    credit: ['Caution Signs at South Korean Train Station..jpg', 'John Seung-Hwan Shin', 'CC BY 3.0', 'https://creativecommons.org/licenses/by/3.0', 'https://commons.wikimedia.org/wiki/File:Caution_Signs_at_South_Korean_Train_Station..jpg'],
    areas: [
      t('계단주의', tr(['Mind the steps', '階段注意', '小心台阶', 'Cẩn thận bậc thang']), [0.352, 0.41, 0.366, 0.124]),
      s({ en: 'Warning: you could trip on the steps', ja: '注意：段差でつまずくおそれ', zh: '警告：小心台阶绊倒', vi: 'Cảnh báo: có thể vấp bậc thang', ko: '경고: 계단에 걸려 넘어질 수 있어요' }, [0.142, 0.447, 0.156, 0.22]),
      t('階段注意', tr(['Mind the steps', '階段注意', '小心台阶', 'Cẩn thận bậc thang', '계단 주의']), [0.718, 0.564, 0.114, 0.044]),
      t('Warning; Steps ahead', tr(['Warning: steps ahead', '注意：この先階段', '注意：前方台阶', 'Cảnh báo: phía trước có bậc thang', '주의: 앞에 계단']), [0.356, 0.578, 0.345, 0.073]),
    ],
  },
  'notice-wiheom': {
    credit: ['Korean Sign - Overspeed Is Dangerous 1.jpg', 'P.Ctnt', 'Public domain', '', 'https://commons.wikimedia.org/wiki/File:Korean_Sign_-_Overspeed_Is_Dangerous_1.jpg'],
    areas: [
      t('과속은위험', tr(['Speeding is dangerous', 'スピードの出しすぎは危険', '超速危险', 'Chạy quá tốc độ rất nguy hiểm']), [0.289, 0.422, 0.355, 0.073]),
      t('교통사고신고 (033)112', tr(['Report traffic accidents: (033) 112', '交通事故の通報：（033）112', '交通事故报警：（033）112', 'Báo tai nạn giao thông: (033) 112']), [0.344, 0.745, 0.258, 0.047]),
      t('아름다운 추모원', tr(['Beautiful Memorial Park (a name)', '美しい追慕園（名前）', '美丽追思园（名称）', 'Công viên tưởng niệm đẹp (tên)']), [0.305, 0.854, 0.312, 0.115]),
    ],
  },
  'transit-gonghang': {
    credit: ["A10 Incheon Int'l Airport Station Sign.JPG", '주행거리계', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:A10_Incheon_Int%27l_Airport_Station_Sign.JPG'],
    areas: [
      t('인천국제공항', tr(['Incheon International Airport', '仁川国際空港', '仁川国际机场', 'Sân bay quốc tế Incheon']), [0.406, 0.427, 0.258, 0.073]),
      t("Incheon Int'l Airport", tr(['Incheon International Airport', '仁川国際空港', '仁川国际机场', 'Sân bay quốc tế Incheon', '인천국제공항']), [0.409, 0.516, 0.255, 0.042]),
      t('仁川國際空港', tr(['Incheon International Airport', '仁川国際空港', '仁川国际机场', 'Sân bay quốc tế Incheon', '인천국제공항 (한자)']), [0.457, 0.571, 0.18, 0.039]),
      t('공항화물청사', tr(['Airport cargo terminal', '空港貨物庁舎', '机场货运站', 'Nhà ga hàng hóa sân bay']), [0.428, 0.708, 0.189, 0.036]),
    ],
  },
  'transit-jihacheol': {
    credit: ['Seoul-subway-Jongno-3-ga-station-7-entrance.jpg', 'LERK', 'CC BY 2.5', 'https://creativecommons.org/licenses/by/2.5', 'https://commons.wikimedia.org/wiki/File:Seoul-subway-Jongno-3-ga-station-7-entrance.jpg'],
    areas: [
      t('커피·호프', tr(['Coffee and beer', 'コーヒー・ビール', '咖啡·啤酒', 'Cà phê và bia']), [0.109, 0.25, 0.073, 0.137]),
      t('종로3가', tr(['Jongno 3-ga (the station name)', '鍾路3街（駅名）', '钟路3街（站名）', 'Jongno 3-ga (tên ga)']), [0.508, 0.41, 0.036, 0.074]),
      t('고래횟집', tr(['Gorae (Whale) raw-fish restaurant', 'クジラ刺身店', '鲸鱼生鱼片店', 'Quán gỏi cá Gorae']), [0.013, 0.5, 0.133, 0.031]),
      t('지하철입구', tr(['Subway entrance', '地下鉄入口', '地铁入口', 'Lối vào tàu điện ngầm']), [0.073, 0.621, 0.042, 0.117]),
      t('지하철입구', tr(['Subway entrance', '地下鉄入口', '地铁入口', 'Lối vào tàu điện ngầm']), [0.896, 0.625, 0.047, 0.121]),
      t('3호선 종로3가', tr(['Line 3, Jongno 3-ga', '3号線 鍾路3街', '3号线 钟路3街', 'Tuyến 3, Jongno 3-ga']), [0.484, 0.728, 0.271, 0.022]),
    ],
  },
  'transit-yeok': {
    credit: ['Dongdaegu station sign Daegu metro line1 20170504 134646.jpg', 'Dongchan0417', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:Dongdaegu_station_sign_Daegu_metro_line1_20170504_134646.jpg'],
    areas: [
      t('동대구역', tr(['Dongdaegu Station', '東大邱駅', '东大邱站', 'Ga Dongdaegu']), [0.375, 0.557, 0.156, 0.052]),
      t('Dongdaegu Station', tr(['Dongdaegu Station', '東大邱駅', '东大邱站', 'Ga Dongdaegu', '동대구역']), [0.539, 0.563, 0.188, 0.031]),
      t('동구청(큰고개)', tr(['Dong-gu Office (Keungogae): the next station', '東区庁（クンコゲ）：次の駅', '东区厅（大岭）：下一站', 'Văn phòng quận Dong-gu (Keungogae): ga sau']), [0.788, 0.56, 0.127, 0.028]),
      t('신천(경북대입구)', tr(['Sincheon (Kyungpook Nat’l Univ. entrance): the station before', '新川（慶北大入口）：前の駅', '新川（庆北大入口）：上一站', 'Sincheon (cổng ĐH Kyungpook): ga trước']), [0.191, 0.573, 0.149, 0.033]),
      s({ en: 'Arrow: this way to Sincheon', ja: '矢印：新川方面', zh: '箭头：往新川方向', vi: 'Mũi tên: hướng Sincheon', ko: '화살표: 신천 쪽' }, [0.125, 0.583, 0.055, 0.063]),
      t('東大邱驛·东大邱站·東大邱駅', tr(['Dongdaegu Station (in Chinese and Japanese)', '東大邱駅（中国語・日本語）', '东大邱站（中文、日文）', 'Ga Dongdaegu (tiếng Trung, tiếng Nhật)', '동대구역 (한자·중국어·일본어)']), [0.541, 0.596, 0.2, 0.024]),
      t('(신세계백화점)', tr(['(Shinsegae Department Store)', '（新世界百貨店）', '（新世界百货店）', '(Trung tâm thương mại Shinsegae)']), [0.383, 0.609, 0.139, 0.026]),
    ],
  },
  'svc-daiso': {
    credit: ['Daiso Namdaemun-ro No.1 store.JPG', 'Kirakirameister', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:Daiso_Namdaemun-ro_No.1_store.JPG'],
    areas: [
      t('daiso', tr(['Daiso (the logo)', 'ダイソー（ロゴ）', '大创（标志）', 'Daiso (logo)', '다이소 (로고)']), [0.234, 0.081, 0.129, 0.167]),
      t('다이소', null, [0.4, 0.104, 0.364, 0.117]),
      t('직원모집', tr(['Now hiring', 'スタッフ募集', '招聘员工', 'Tuyển nhân viên']), [0.17, 0.571, 0.045, 0.023]),
    ],
  },
  'svc-starbucks': {
    credit: ['Starbucks-seoul.JPG', 'Fusebok', 'Public domain', '', 'https://commons.wikimedia.org/wiki/File:Starbucks-seoul.JPG'],
    areas: [
      t('STARBUCKS COFFEE', tr(['Starbucks Coffee', 'スターバックスコーヒー', '星巴克咖啡', 'Starbucks Coffee', '스타벅스 커피']), [0.568, 0.164, 0.109, 0.166]),
      t('스타벅스커피', tr(['Starbucks Coffee', 'スターバックスコーヒー', '星巴克咖啡', 'Starbucks Coffee']), [0.205, 0.592, 0.551, 0.106]),
      t('화장실 TOILET', tr(['Toilet', 'トイレ', '洗手间', 'Nhà vệ sinh']), [0.105, 0.621, 0.109, 0.068]),
      t('일반음식점', tr(['General restaurant (the licence type)', '一般飲食店（営業許可の種類）', '一般餐饮店（营业类别）', 'Nhà hàng thông thường (loại giấy phép)']), [0.205, 0.725, 0.049, 0.02]),
    ],
  },
  'food-mcdonalds': {
    credit: ["McDonald's Biff-square branch Busan Korea 20090223.jpg", 'LERK', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:McDonald%27s_Biff-square_branch_Busan_Korea_20090223.jpg'],
    areas: [
      t('24 hour OPEN', tr(['Open 24 hours', '24時間営業', '24小时营业', 'Mở cửa 24 giờ', '24시간 영업']), [0.254, 0.063, 0.066, 0.118]),
      t('맥도날드', null, [0.477, 0.1, 0.246, 0.088]),
      t("McDonald's", tr(["McDonald's", 'マクドナルド', '麦当劳', "McDonald's", '맥도날드']), [0.494, 0.194, 0.221, 0.063]),
      t('맥도날드 런치', tr(["McDonald's lunch (deal)", 'マクドナルドのランチ', '麦当劳午餐', "Bữa trưa McDonald's"]), [0.631, 0.317, 0.115, 0.058]),
      t('영화표 1장 공짜!', tr(['One free movie ticket!', '映画チケット1枚無料！', '免费送一张电影票！', 'Tặng 1 vé xem phim!']), [0.813, 0.701, 0.078, 0.042]),
    ],
  },
  'svc-cu': {
    credit: ['Convenience Store CU Arirang Hotel 20120803.jpg', 'hyolee2', 'CC BY-SA 3.0', 'https://creativecommons.org/licenses/by-sa/3.0', 'https://commons.wikimedia.org/wiki/File:Convenience_Store_CU_Arirang_Hotel_20120803.jpg'],
    areas: [
      t('CU', tr(['CU (a convenience store, said 씨유)', 'CU（コンビニ、씨유）', 'CU（便利店，读 씨유）', 'CU (cửa hàng tiện lợi, đọc 씨유)', '씨유 (편의점)']), [0.516, 0.339, 0.121, 0.083]),
      t('아리랑', tr(['Arirang (the hotel name)', 'アリラン（ホテル名）', '阿里郎（酒店名）', 'Arirang (tên khách sạn)']), [0.006, 0.443, 0.078, 0.047]),
      t('객실료 ₩46,000 ROOM', tr(['Room rate: 46,000 won', '客室料金 46,000ウォン', '房费 46,000 韩元', 'Giá phòng 46.000 won']), [0.879, 0.464, 0.094, 0.104]),
    ],
  },
  'svc-gs25': {
    credit: ['GS25, the convenience store in our neighborhood.jpg', 'Ninanoday', 'CC0', 'http://creativecommons.org/publicdomain/zero/1.0/deed.en', 'https://commons.wikimedia.org/wiki/File:GS25,_the_convenience_store_in_our_neighborhood.jpg'],
    areas: [
      t('HONEY GYM', tr(['Honey Gym (a gym)', 'ハニージム（ジム）', 'Honey Gym（健身房）', 'Honey Gym (phòng tập)', '허니짐 (헬스장)']), [0.165, 0.078, 0.502, 0.051]),
      t('GS25', tr(['GS25 (a convenience store, said 지에스이십오)', 'GS25（コンビニ、지에스이십오）', 'GS25（便利店，读 지에스이십오）', 'GS25 (cửa hàng tiện lợi, đọc 지에스이십오)', '지에스이십오 (편의점)']), [0.422, 0.387, 0.216, 0.051]),
      t('ATM', tr(['ATM (cash machine)', 'ATM', '自动取款机', 'ATM (máy rút tiền)', '현금 인출기']), [0.516, 0.506, 0.107, 0.029]),
    ],
  },
  'svc-oliveyoung': {
    credit: ['Olive Young Myeongdong.jpg', 'Sgroey', 'CC BY-SA 4.0', 'https://creativecommons.org/licenses/by-sa/4.0', 'https://commons.wikimedia.org/wiki/File:Olive_Young_Myeongdong.jpg'],
    areas: [
      t('OLIVE YOUNG', tr(['Olive Young (a beauty store, said 올리브영)', 'オリーブヤング（コスメ店、올리브영）', 'Olive Young（美妆店，读 올리브영）', 'Olive Young (cửa hàng mỹ phẩm, đọc 올리브영)', '올리브영 (화장품 가게)']), [0.477, 0.236, 0.398, 0.085]),
      t('PLEASE PREPARE YOUR PHYSICAL PASSPORT (FOR IMMEDIATE TAX REFUND)', tr(['Please have your passport ready (for an immediate tax refund)', 'パスポートをご用意ください（即時免税のため）', '请准备好护照原件（即时退税）', 'Vui lòng chuẩn bị hộ chiếu (để hoàn thuế ngay)', '여권을 준비해 주세요 (즉시 세금 환급)']), [0.145, 0.453, 0.422, 0.024]),
      t('ENTRANCE 入口 입구', tr(['Entrance', '入口', '入口', 'Lối vào']), [0.748, 0.713, 0.052, 0.121]),
    ],
  },
};
