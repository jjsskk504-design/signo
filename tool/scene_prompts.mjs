// Writes docs/scene_prompts.md: an image prompt for every study card that
// has no scene yet, so scenes can be made with an image generator and
// added to assets/content/scenes.json.
//   node tool/scene_prompts.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const decks = JSON.parse(readFileSync(join(root, 'assets/content/decks.json'), 'utf8')).decks;
const scenes = JSON.parse(readFileSync(join(root, 'assets/content/scenes.json'), 'utf8'));

// Where each kind of sign hangs, with {ko} for the sign's exact text.
const SETTING = {
  food: 'outside a small Korean restaurant or café on a busy city street, the sign "{ko}" above the entrance',
  menu: 'at the entrance of a Korean restaurant, reading a menu board or ordering sign that says "{ko}"',
  transit: 'in a Seoul subway station or at a bus stop, checking a direction sign that says "{ko}"',
  notices: 'in front of a door or wall where a notice that says "{ko}" is posted',
  pay: 'at the door or counter of a shop, reading a sign that says "{ko}"',
  services: 'in front of a convenience store, shop or public building with the sign "{ko}"',
  medical: 'outside a clinic or pharmacy on a city street with the sign "{ko}"',
  travel: 'in a hotel lobby or tourist area, looking at a sign that says "{ko}"',
};

const STYLE =
  'Photorealistic street photo, natural daylight, eye level, shallow depth of field. ' +
  'She stands on the left, three-quarter view, looking up at the sign on the right; ' +
  'lighting, shadows and perspective match the place. The Korean text "{ko}" must be ' +
  'spelled exactly and be clearly readable. 4:3 landscape, 1448 x 1086.';

const lines = [
  '# 간판 장면 프롬프트',
  '',
  '홈의 "오늘 읽을 간판" 카드에 쓸 장면 이미지를 만들기 위한 프롬프트예요.',
  '이미지를 만들면 `assets/scenes/<카드 id>.webp`(또는 .jpg)로 저장하고,',
  '`assets/content/scenes.json`의 `scenes`에 같은 카드 id로 추가하세요.',
  '장면이 없는 간판은 앱이 그 간판의 실제 사진을 그대로 보여 줘요.',
  '',
  '**모든 장면에 같은 인물:** ' + scenes.character,
  '',
  '생성된 이미지의 한글이 틀리게 나오는 경우가 많으니, 간판 글자가 정확한지 꼭 확인하세요.',
  '',
];
let missing = 0;
for (const d of decks) {
  const todo = d.cards.filter((c) => !scenes.scenes[c.id]);
  if (!todo.length) continue;
  lines.push(`## ${d.title.ko ?? d.title.en}`, '');
  for (const c of todo) {
    missing++;
    const setting = (SETTING[d.id] ?? SETTING.services).replaceAll('{ko}', c.textKo);
    lines.push(
      `### ${c.textKo} (\`${c.id}\`)`,
      '',
      '```',
      `${scenes.character} She is ${setting}. ${STYLE.replaceAll('{ko}', c.textKo)}`,
      '```',
      '',
    );
  }
}
writeFileSync(join(root, 'docs/scene_prompts.md'), lines.join('\n'));
console.log(`${missing} prompts for cards without a scene → docs/scene_prompts.md`);
