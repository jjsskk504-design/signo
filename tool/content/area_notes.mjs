// What a line on a bundled photo means, in a sentence or two, keyed by the
// line's text (see tool/build_photo_content.mjs). Shown under the
// translation when the line is tapped in photo analysis. Lines whose
// translation says it all have no note.
const N = (en, ja, zh, vi, ko) => ({ en, ja, zh, vi, ko });

export const AREA_NOTES = {
  // Gimbap shop
  '찐이네 김밥': N(
    'The shop name: “Jjini’s place” + gimbap (seaweed rice rolls). -네 after a name means “that person’s family or shop”.',
    '店名です。「チニの家」+キンパ(海苔巻き)。名前の後の -네 は「〜の家・〜の店」という意味です。',
    '店名:“Jjini家”+紫菜包饭。名字后面的 -네 表示“某人家的、某人的店”。',
    'Tên quán: “nhà Jjini” + gimbap (cơm cuộn rong biển). -네 sau tên người nghĩa là “nhà/quán của người đó”.',
    '가게 이름이에요. 이름 뒤의 -네는 “누구네 집·가게”라는 뜻이에요.'),
  '단체주문환영': N(
    'They gladly take big orders, e.g. for an office or a picnic. Call ahead with the number on the sign.',
    '会社やピクニック用などの大量注文を歓迎します。看板の番号に前もって電話しましょう。',
    '欢迎大量订购,比如公司聚餐或郊游。可提前拨打招牌上的电话。',
    'Quán nhận đơn lớn, ví dụ cho công ty hay dã ngoại. Hãy gọi trước theo số trên biển.',
    '회사나 소풍 등 많은 양의 주문을 받는다는 뜻이에요.'),
  '원주 전지역 신속배달': N(
    'They deliver quickly anywhere in Wonju, the city where the shop is.',
    'この店がある原州市内ならどこでも素早く配達します。',
    '店铺所在的原州市内各地都可快速送达。',
    'Quán giao nhanh đến mọi nơi trong thành phố Wonju.',
    '가게가 있는 원주 어디든 빨리 배달해 준다는 뜻이에요.'),
  '김밥메뉴': N(
    'The menu board for gimbap. Prices below are in won (원).',
    'キンパのメニュー表です。下の値段はウォン(원)です。',
    '紫菜包饭的菜单,下面的价格单位是韩元(원)。',
    'Bảng thực đơn gimbap. Giá bên dưới tính bằng won (원).',
    '김밥 메뉴판이에요.'),
  '참치김밥 2,500원': N(
    'Gimbap filled with canned tuna mixed with mayonnaise, one of the most popular kinds.',
    'ツナマヨ入りのキンパで、定番の人気メニューです。',
    '包金枪鱼蛋黄酱的紫菜包饭,是最受欢迎的口味之一。',
    'Gimbap nhân cá ngừ trộn mayonnaise, một trong những loại được ưa chuộng nhất.',
    '마요네즈에 버무린 참치가 들어간 인기 김밥이에요.'),
  '(단품) 기본김밥 2,000원': N(
    'The plain, cheapest gimbap with egg, pickled radish and vegetables. 단품 means it is sold on its own, not in a set.',
    '卵・たくあん・野菜が入った一番安い基本のキンパ。단품 は「単品」でセットではありません。',
    '包鸡蛋、腌萝卜和蔬菜的最便宜的基本款。단품 指单点,不是套餐。',
    'Gimbap cơ bản, rẻ nhất, có trứng, củ cải muối và rau. 단품 nghĩa là bán lẻ, không theo set.',
    '가장 기본적인 김밥이에요. 단품은 세트가 아니라 하나만 판다는 뜻이에요.'),

  // Gukbap menu
  '국밥 7,000': N(
    'Gukbap is rice in a hot soup; this shop’s broth is made from beef head (see the note at the bottom).',
    'クッパはご飯入りの熱いスープ。この店は牛の頭でスープを取っています(下の注記参照)。',
    '汤饭是把米饭泡在热汤里;这家店用牛头熬汤(见下方说明)。',
    'Gukbap là cơm chan canh nóng; nước dùng quán này nấu từ đầu bò (xem ghi chú ở dưới).',
    '뜨거운 국물에 밥을 만 음식이에요.'),
  '따로국밥 8,000': N(
    '따로 means “separately”: the soup and the rice come in different bowls.',
    '따로 は「別々に」。スープとご飯が別の器で出ます。',
    '따로 意思是“分开”,汤和饭分两碗上。',
    '따로 nghĩa là “riêng”: canh và cơm để ở hai bát khác nhau.',
    '국과 밥이 따로 나온다는 뜻이에요.'),
  '따로국밥(특) 10,000': N(
    '특 (special) means a larger serving with more meat.',
    '특(特)は量や肉が多い大盛りです。',
    '특(特)表示分量更大、肉更多。',
    '특 (đặc biệt) nghĩa là phần lớn hơn, nhiều thịt hơn.',
    '특은 양이 더 많은 특별 메뉴라는 뜻이에요.'),
  '국밥(포장 - 7,000)': N(
    '포장 means takeaway: you can take the gukbap home for the same price.',
    '포장 は「持ち帰り」。同じ値段で持ち帰りできます。',
    '포장 指打包外带,价格相同。',
    '포장 nghĩa là mang về; giá giống như ăn tại quán.',
    '포장은 가져갈 수 있다는 뜻이에요.'),
  '공기밥 1,000': N(
    'An extra bowl of steamed rice, ordered on the side.',
    '追加で頼むご飯一杯です。',
    '另点的一碗白米饭。',
    'Một bát cơm trắng gọi thêm.',
    '추가로 시키는 밥 한 그릇이에요.'),
  '소주 4,000': N('Soju, a clear Korean liquor, sold by the bottle.', '焼酎。韓国の透明なお酒で、瓶で売られます。', '烧酒,韩国透明的酒,按瓶卖。', 'Soju, rượu trắng của Hàn Quốc, bán theo chai.', '병으로 파는 소주예요.'),
  '맥주 4,000': N('Beer, sold by the bottle.', 'ビール。瓶で売られます。', '啤酒,按瓶卖。', 'Bia, bán theo chai.', '병으로 파는 맥주예요.'),
  '*국내산 소머리': N(
    'Restaurants must show where ingredients come from. 국내산 = produced in Korea; 소머리 = beef head, used for the broth.',
    '飲食店は原産地の表示が義務です。국내산=国産、소머리=牛の頭(スープの材料)。',
    '餐厅必须标明食材产地。국내산=韩国产,소머리=牛头(熬汤用)。',
    'Quán ăn phải ghi rõ xuất xứ nguyên liệu. 국내산 = sản xuất ở Hàn Quốc; 소머리 = đầu bò, dùng nấu nước dùng.',
    '식당은 재료의 원산지를 표시해야 해요.'),
  '*고추가루(국내산,중국산)': N(
    'Origin label: the chili powder is a mix of Korean and Chinese chili.',
    '原産地表示:唐辛子粉は国産と中国産を混ぜています。',
    '产地标示:辣椒粉混合了韩国产和中国产。',
    'Ghi xuất xứ: ớt bột là loại trộn ớt Hàn Quốc và Trung Quốc.',
    '원산지 표시: 고춧가루는 국산과 중국산을 섞었다는 뜻이에요.'),
  '*배추, 무우(국내산)': N(
    'Origin label: the cabbage and radish for the kimchi are grown in Korea.',
    '原産地表示:キムチの白菜と大根は国産です。',
    '产地标示:做泡菜的白菜和萝卜是韩国产。',
    'Ghi xuất xứ: cải thảo và củ cải làm kimchi được trồng ở Hàn Quốc.',
    '원산지 표시: 김치의 배추와 무가 국산이라는 뜻이에요.'),

  // Coffee shop, convenience store, restroom, parking
  '커피숍': N('“Coffee shop” written in Hangul. Many words for new things are English loanwords like this.', 'ハングルで書いた「コーヒーショップ」。新しいものの名前はこうした英語由来の言葉が多いです。', '用韩文写的“coffee shop”。很多新事物的名称都是这样的英语外来词。', '“Coffee shop” viết bằng Hangul. Nhiều từ chỉ đồ mới là từ mượn tiếng Anh như vậy.', '영어 coffee shop을 한글로 쓴 말이에요.'),
  '24시 OPEN': N('Open 24 hours, every day; 시 here means “hour”.', '毎日24時間営業。ここの 시 は「時」。', '每天24小时营业;这里的 시 指“小时”。', 'Mở cửa 24 giờ mỗi ngày; 시 ở đây là “giờ”.', '하루 24시간 연다는 뜻이에요.'),

  // Subway
  '나가는 곳': N('The exit. In Korean stations exits are numbered; follow yellow signs with the exit number you need.', '出口です。韓国の駅の出口には番号があり、黄色い案内板で目的の番号を探します。', '出口。韩国车站的出口有编号,跟着黄色指示牌找你要的出口号。', 'Lối ra. Ở ga Hàn Quốc lối ra được đánh số; theo biển vàng có số lối ra bạn cần.', '역에서 밖으로 나가는 출구예요.'),
  '5 나가는 곳': N('Exit number 5. Station exits are numbered; this one leads to COEX.', '5番出口。駅の出口は番号で案内され、ここはCOEXに出ます。', '5号出口。车站出口按编号指引,这个出口通往COEX。', 'Lối ra số 5. Lối ra của ga được đánh số; lối này dẫn đến COEX.', '5번 출구예요.'),
  '삼성동 방면': N('방면 means “toward”: this exit leads toward the Samseong-dong neighborhood.', '방면 は「方面」。この出口はサムソン洞方面に出ます。', '방면 意思是“方向”,这个出口通往三成洞。', '방면 nghĩa là “hướng về”: lối này dẫn về phía Samseong-dong.', '삼성동 쪽으로 나간다는 뜻이에요.'),
  '타는 곳': N('Where you get on the train: the platform.', '電車に乗る場所、つまりホームです。', '上车的地方,也就是站台。', 'Nơi lên tàu, tức là sân ga.', '열차를 타는 승강장이에요.'),
  'KTX 타는 곳 아님': N('Not for KTX high-speed trains; they leave from another platform. 아님 means “is not”.', 'KTX(高速鉄道)はここではなく別のホームです。아님 は「〜ではない」。', 'KTX高铁不在这里上车,在别的站台。아님 意思是“不是”。', 'Tàu cao tốc KTX không đi từ đây mà từ sân ga khác. 아님 nghĩa là “không phải”.', 'KTX는 여기서 타지 않는다는 뜻이에요.'),
  '경의중앙선': N('The name of a subway/commuter rail line (Gyeongui–Jungang Line). Each line has its own color.', '電車の路線名(京義・中央線)。路線ごとに色が決まっています。', '地铁/电铁线路名(京义中央线),每条线都有自己的颜色。', 'Tên tuyến tàu điện (tuyến Gyeongui–Jungang). Mỗi tuyến có một màu riêng.', '전철 노선 이름이에요.'),
  '망우 덕소 양평 용문': N('Stations this way, toward the end of the line at Yongmun.', 'この方向にある駅で、終点は龍門(ヨンムン)です。', '这个方向的车站,终点是龙门。', 'Các ga theo hướng này, về phía ga cuối Yongmun.', '이쪽으로 가는 역들이에요.'),

  // DMZ checkpoint
  '북진교 민통초소': N('A Civilian Control Line checkpoint near the DMZ at Bukjin Bridge. Soldiers check who may pass.', 'DMZ近くの北進橋にある民間人統制線の検問所。兵士が通行を確認します。', '北进桥附近DMZ的民间人控制线哨所,士兵会检查谁可以通过。', 'Trạm kiểm soát dân sự gần DMZ ở cầu Bukjin; binh lính kiểm tra ai được đi qua.', '민간인 통제선 검문소예요.'),
  '허가자외 출입금지': N('No entry unless you have a permit. Do not go past this point.', '許可のある人以外は立ち入り禁止。ここから先へ進まないでください。', '除持许可者外禁止入内,请不要越过这里。', 'Cấm vào nếu không có giấy phép. Đừng đi qua điểm này.', '허가받은 사람만 들어갈 수 있다는 뜻이에요.'),
  '출입시간 05:40~19:20': N('The hours when people with permits may pass, in 24-hour time.', '許可者が通行できる時間(24時間表記)です。', '持许可者可以通行的时间(24小时制)。', 'Giờ người có giấy phép được đi qua (giờ 24 tiếng).', '드나들 수 있는 시간이에요.'),
  '제5978부대': N('The number of the army unit that runs this checkpoint.', 'この検問所を管理する部隊の番号です。', '管理这个哨所的部队番号。', 'Số hiệu đơn vị quân đội quản lý trạm này.', '이곳을 맡은 군부대 번호예요.'),
  '102보충대': N('An army reception battalion where new soldiers report for service.', '新兵が入隊手続きをする陸軍の補充隊です。', '新兵报到入伍的陆军补充队。', 'Tiểu đoàn tiếp nhận nơi tân binh trình diện nhập ngũ.', '입대하는 군인이 처음 가는 부대예요.'),

  // Pharmacy notice
  '마스크판매 요일별 5부제 시행안내': N(
    'In 2020, during COVID-19, Korea rationed masks: you could buy them only on the weekday set by the last digit of your birth year.',
    '2020年のコロナ禍で、マスクは生まれ年の末尾の数字で決まる曜日にしか買えませんでした。',
    '2020年新冠疫情期间,韩国按出生年份尾数规定每人只能在指定的星期几买口罩。',
    'Năm 2020, mùa COVID-19, Hàn Quốc chia lượt mua khẩu trang theo số cuối năm sinh.',
    '2020년 코로나19 때 출생년도 끝자리에 따라 마스크를 사는 요일을 정한 제도예요.'),
  '시행일 : 2020년 3월 9일(월요일)부터 ~': N('When the rule started. 부터 means “from”.', '制度が始まった日。부터 は「〜から」。', '规定开始的日期。부터 意思是“从……起”。', 'Ngày bắt đầu áp dụng. 부터 nghĩa là “từ”.', '제도를 시작한 날이에요.'),
  '1주일간 구매한도 : 1인 2매 (신분증 지참!)': N('Each person could buy two masks a week and had to show an ID card at the pharmacy.', '一人一週間に2枚まで。薬局で身分証の提示が必要でした。', '每人每周限买2个,在药店需出示身份证。', 'Mỗi người được mua 2 chiếc mỗi tuần và phải xuất trình giấy tờ tùy thân.', '한 사람이 일주일에 두 장까지, 신분증이 필요했어요.'),
  '출생년도 끝자리에 따라 구입가능한 사람': N('The table: find your birth year’s last digit to see your day. ○○○ stands for the first three digits.', '表の見方:生まれ年の末尾の数字で曜日が決まります。○○○ は最初の3桁です。', '表格看法:按出生年份尾数找到对应的日子,○○○ 代表前三位数字。', 'Cách đọc bảng: tìm số cuối năm sinh để biết ngày được mua. ○○○ là ba chữ số đầu.', '태어난 해의 끝자리로 살 수 있는 요일을 정했어요.'),
  '공적 마스크': N('Masks the government supplied to pharmacies in 2020 and sold at a fixed low price.', '2020年に政府が薬局へ供給し、安い決まった値段で売ったマスクです。', '2020年政府供应给药店、以固定低价出售的口罩。', 'Khẩu trang nhà nước cấp cho nhà thuốc năm 2020, bán với giá thấp cố định.', '정부가 약국에 공급해 정해진 값에 판 마스크예요.'),
  'KF 80 마스크': N('KF80 is a Korean filter grade: it blocks at least 80 % of fine dust.', 'KF80は韓国のフィルター規格で、微細な粒子を80%以上防ぎます。', 'KF80是韩国口罩过滤等级,可阻挡80%以上的细微颗粒。', 'KF80 là chuẩn lọc của Hàn Quốc: chặn ít nhất 80 % bụi mịn.', '미세 입자를 80% 이상 막는 마스크예요.'),
  'KF 94 마스크': N('KF94 blocks at least 94 % of fine particles, close to an N95/FFP2 mask.', 'KF94は微細な粒子を94%以上防ぎ、N95やFFP2に近い性能です。', 'KF94可阻挡94%以上的细微颗粒,接近N95/FFP2。', 'KF94 chặn ít nhất 94 % hạt mịn, gần bằng khẩu trang N95/FFP2.', '미세 입자를 94% 이상 막는 마스크예요.'),
  '품절': N(
    'There is no stock left, so you can’t buy it right now. You see it on shop windows, menus and vending machines.',
    '在庫がなく今は買えません。店の窓やメニュー、自販機でよく見かけます。',
    '没有库存,现在买不到。常见于店铺橱窗、菜单和自动售货机。',
    'Không còn hàng nên hiện không mua được. Hay thấy ở cửa kính, thực đơn và máy bán hàng.',
    '물건이 다 팔려서 지금은 살 수 없다는 뜻이에요.'),
  '누리약국': N('A pharmacy named Nuri. Pharmacies (약국) sell common medicines; look for the green 약 sign.', 'ヌリという名前の薬局。약국 では一般的な薬が買えます。緑の「약」の看板が目印です。', '名叫Nuri的药店。药店(약국)可以买常用药,认准绿色的“약”字招牌。', 'Nhà thuốc tên Nuri. 약국 bán thuốc thông dụng; tìm biển chữ 약 màu xanh.', '누리라는 이름의 약국이에요.'),
  '손조심': N('A door warning: keep your fingers away so they don’t get caught.', 'ドアの注意書き:手を挟まないように気をつけて。', '门上的提示:小心夹手。', 'Cảnh báo trên cửa: cẩn thận kẹp tay khi đóng mở.', '문에 손이 끼지 않게 조심하라는 뜻이에요.'),
  '당기세요': N('Pull the door to open it. Its opposite, 미세요, means push.', 'ドアを引いて開けます。反対の 미세요 は「押してください」。', '拉门打开。相反的 미세요 是“推”。', 'Kéo cửa để mở. Ngược lại, 미세요 nghĩa là đẩy.', '문을 당겨서 열라는 뜻이에요. 반대는 미세요예요.'),
  '출처 : 식품의약품안전처 공고 제2020-105호': N('Where the rule comes from: an official notice of the government food and drug agency.', '制度の出典:政府の食品医薬品安全処の公告です。', '规定出处:政府食品药品安全处的公告。', 'Nguồn của quy định: thông báo chính thức của cơ quan an toàn thực phẩm và dược phẩm.', '이 안내의 근거가 된 정부 공고예요.'),

  // Hospital
  '서울권역 응급의료센터': N('The Seoul regional emergency medical center: the big ER for serious cases. In an emergency call 119.', 'ソウル圏域救急医療センター:重症の救急患者を受け入れます。緊急時は119番。', '首尔区域急救医疗中心,接收重症急诊。紧急情况请拨119。', 'Trung tâm cấp cứu khu vực Seoul, nhận ca nặng. Khẩn cấp hãy gọi 119.', '심한 응급 환자를 받는 큰 응급실이에요.'),
  'EMERGENCY': N('The way to the emergency room (응급실).', '救急外来(응급실)への案内です。', '通往急诊室(응급실)的方向。', 'Lối đến phòng cấp cứu (응급실).', '응급실로 가는 길이에요.'),
  '서울대학교병원': N('Seoul National University Hospital, one of Korea’s largest hospitals. Its short name is 서울대병원.', 'ソウル大学校病院。韓国最大級の病院で、略して 서울대병원。', '首尔大学医院,韩国最大的医院之一,简称 서울대병원。', 'Bệnh viện Đại học Quốc gia Seoul, một trong những bệnh viện lớn nhất Hàn Quốc; gọi tắt 서울대병원.', '줄여서 서울대병원이라고 해요.'),
  '어린이병원': N('The hospital for children.', '子どものための病院です。', '儿童专科医院。', 'Bệnh viện dành cho trẻ em.', '어린이를 치료하는 병원이에요.'),
  '치과병원': N('The dental hospital.', '歯の病院です。', '牙科医院。', 'Bệnh viện răng hàm mặt.', '이를 치료하는 병원이에요.'),
  // Dental clinic
  '서울미소치과': N('The clinic name: Seoul + 미소 (“smile”) + 치과 (dentist). Clinics often end their name with what they treat.',
    '医院名です。ソウル+미소(笑顔)+치과(歯科)。医院名の最後に診療科が付くことが多いです。',
    '诊所名:首尔+미소(微笑)+치과(牙科)。很多诊所会把科别放在名字最后。',
    'Tên phòng khám: Seoul + 미소 (“nụ cười”) + 치과 (nha khoa). Phòng khám thường đặt chuyên khoa ở cuối tên.',
    '서울 + 미소 + 치과. 병원 이름 끝에 진료 과목이 붙는 경우가 많아요.'),
  '치과의원': N('의원 is a small clinic with one or a few doctors; a bigger one is a 병원 (hospital).',
    '의원は医師が一人か数人の小さな医院で、大きいところは병원(病院)です。',
    '의원是只有一两位医生的小诊所,规模大的叫병원(医院)。',
    '의원 là phòng khám nhỏ có một vài bác sĩ; nơi lớn hơn là 병원 (bệnh viện).',
    '의원은 의사가 한두 명인 작은 병원이고, 큰 곳은 병원이라고 해요.'),
};
