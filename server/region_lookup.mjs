// The region (시·도 and 시·군·구) at a position, from Kakao Local's
// coord2regioncode. The REST key stays on the server (KAKAO_REST_API_KEY);
// without it the lookup is off and the app keeps its own nearest-시·도 guess.
// Positions are only passed on to Kakao for this one answer: never stored or
// logged here.

/** The app's region names (as posts are tagged), from Kakao's 시·도 names. */
const SIDO = {
  서울특별시: '서울', 부산광역시: '부산', 대구광역시: '대구', 인천광역시: '인천', 광주광역시: '광주',
  대전광역시: '대전', 울산광역시: '울산', 세종특별자치시: '세종', 경기도: '경기', 강원도: '강원',
  강원특별자치도: '강원', 충청북도: '충북', 충청남도: '충남', 전라북도: '전북', 전북특별자치도: '전북',
  전라남도: '전남', 경상북도: '경북', 경상남도: '경남', 제주특별자치도: '제주',
};

export class RegionError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

/** Null when [apiKey] is empty: the lookup is off. */
export function createRegionLookup({
  apiKey = process.env.KAKAO_REST_API_KEY ?? '',
  baseUrl = 'https://dapi.kakao.com/v2/local/geo/coord2regioncode.json',
  timeoutMs = 8000,
  fetchImpl = fetch,
  perMinute = 20,
} = {}) {
  if (!apiKey) return null;
  const recent = new Map();
  return {
    async lookup(lat, lng, who = '') {
      const now = Date.now();
      const times = (recent.get(who) ?? []).filter((t) => now - t < 60000);
      if (times.length >= perMinute) throw new RegionError(429, 'region_rate_limited');
      recent.set(who, [...times, now]);

      // About 100 m is plenty to name a district.
      const url = `${baseUrl}?x=${lng.toFixed(3)}&y=${lat.toFixed(3)}`;
      const abort = new AbortController();
      const timer = setTimeout(() => abort.abort(), timeoutMs);
      let res;
      try {
        res = await fetchImpl(url, { headers: { Authorization: `KakaoAK ${apiKey}` }, signal: abort.signal });
      } catch {
        throw new RegionError(abort.signal.aborted ? 504 : 502, abort.signal.aborted ? 'region_timeout' : 'region_failed');
      } finally {
        clearTimeout(timer);
      }
      if (res.status === 401 || res.status === 403) throw new RegionError(503, 'region_not_configured');
      if (res.status === 429) throw new RegionError(429, 'region_rate_limited');
      if (!res.ok) throw new RegionError(502, 'region_failed');
      const docs = (await res.json().catch(() => null))?.documents ?? [];
      // The legal-dong answer (B); the administrative one (H) names the same
      // 시·도 and 시·군·구.
      const d = docs.find((x) => x.region_type === 'B') ?? docs[0];
      const sido = d?.region_1depth_name ?? '';
      if (!SIDO[sido]) return { region: null };
      return { region: SIDO[sido], sido, district: d.region_2depth_name || null };
    },
  };
}
