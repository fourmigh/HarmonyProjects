import { http } from '@kit.NetworkKit';
import { SiteCandidate, SitePick } from '../model/Models';
import { PlayPageResolver } from './PlayPageResolver';

const UA: string =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

/** 通过站点搜索接口，用标题查出影片，并验证 m3u8 是否可访问。 */
export class SiteMovieSearcher {
  private static readonly GENERIC: RegExp =
    /^(HD|HD中字|4K|1080[Pp]|720[Pp]|蓝光|超清|高清|中字|国语|完结|已完结|查看详情|更新至.*|全\d+集.*)$/;
  private static readonly SKIP_TITLE: RegExp = /(解说|预告|花絮)/i;

  /**
   * 选中一部电影：按画质从高到低验证，返回第一个可播放的源。
   * 全部不可播放时返回画质最高的候选，playable=false，交给历史标记失效。
   */
  static async pick(baseUrl: string, titles: string[]): Promise<SitePick | null> {
    const merged: Map<string, SiteCandidate> = new Map<string, SiteCandidate>();
    for (let i = 0; i < titles.length; i++) {
      const title: string = titles[i].trim();
      if (title.length === 0) {
        continue;
      }
      const candidates: SiteCandidate[] = await SiteMovieSearcher.searchCandidates(baseUrl, title);
      for (let j = 0; j < candidates.length; j++) {
        const candidate: SiteCandidate = candidates[j];
        const key: string = `${candidate.videoId}/${candidate.sid}`;
        const existing: SiteCandidate | undefined = merged.get(key);
        if (!existing || candidate.qualityRank > existing.qualityRank) {
          merged.set(key, candidate);
        }
      }
    }
    if (merged.size === 0) {
      return null;
    }
    const sorted: SiteCandidate[] = [];
    merged.forEach((value: SiteCandidate) => sorted.push(value));
    sorted.sort((a: SiteCandidate, b: SiteCandidate) => b.qualityRank - a.qualityRank);
    for (let i = 0; i < sorted.length; i++) {
      const candidate: SiteCandidate = sorted[i];
      const videoUrl: string = await PlayPageResolver.resolve(candidate.pageUrl);
      if (videoUrl.length > 0 && await PlayPageResolver.isPlayable(videoUrl, baseUrl)) {
        return { candidate: candidate, videoUrl: videoUrl, playable: true };
      }
    }
    return { candidate: sorted[0], videoUrl: '', playable: false };
  }

  static async searchCandidates(baseUrl: string, title: string): Promise<SiteCandidate[]> {
    if (title.length === 0) {
      return [];
    }
    const url: string =
      `${baseUrl.replace(/\/+$/, '')}/public/auto/search1.html?keyword=${encodeURIComponent(title)}`;
    const html: string = await SiteMovieSearcher.fetch(url);
    if (html.length === 0) {
      return [];
    }
    return SiteMovieSearcher.parse(html, baseUrl)
      .filter((item: SiteCandidate) => SiteMovieSearcher.matches(item.title, title));
  }

  private static async fetch(url: string): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 8000,
        expectDataType: http.HttpDataType.STRING,
        header: {
          'User-Agent': UA
        }
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return '';
      }
      return String(response.result);
    } catch (e) {
      return '';
    } finally {
      request.destroy();
    }
  }

  private static parse(html: string, baseUrl: string): SiteCandidate[] {
    const result: Map<string, SiteCandidate> = new Map<string, SiteCandidate>();
    // 卡片布局：每个 li 里有缩略图角标 + h3 标题
    const liPattern: RegExp = /<li[^>]*>([\s\S]*?)<\/li>/g;
    let li: RegExpExecArray | null = liPattern.exec(html);
    while (li !== null) {
      const block: string = li[1];
      const href: RegExpExecArray | null = /href="\/v\/(\d+)\/(\d+)"/.exec(block);
      if (href) {
        const videoId: string = href[1];
        const sid: string = href[2];
        const titleMatch: RegExpExecArray | null =
          /<h3[^>]*class="[^"]*title[^"]*"[^>]*>[\s\S]*?<a[^>]*>([^<]+)<\/a>/.exec(block);
        const title: string = titleMatch ? titleMatch[1].trim() : '';
        if (title.length > 0 && !SiteMovieSearcher.SKIP_TITLE.test(title)) {
          const qualityMatch: RegExpExecArray | null =
            /class="[^"]*pic-text[^"]*"[^>]*>\s*([^<]+)/.exec(block);
          const quality: string = qualityMatch ? qualityMatch[1].trim() : '';
          SiteMovieSearcher.add(result, baseUrl, videoId, sid, title, quality);
        }
      }
      li = liPattern.exec(html);
    }
    // 兼容简版布局：a 标签直接带标题
    const aPattern: RegExp = /<a href="\/v\/(\d+)\/(\d+)"[^>]*>([\s\S]*?)<\/a>/g;
    let match: RegExpExecArray | null = aPattern.exec(html);
    while (match !== null) {
      const videoId: string = match[1];
      const sid: string = match[2];
      const text: string = match[3]
        .replace(/<[^>]+>/g, '')
        .replace(/&nbsp;/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
      if (text.length > 0 &&
        !SiteMovieSearcher.GENERIC.test(text) &&
        !SiteMovieSearcher.SKIP_TITLE.test(text)) {
        SiteMovieSearcher.add(result, baseUrl, videoId, sid, text, text);
      }
      match = aPattern.exec(html);
    }
    const values: SiteCandidate[] = [];
    result.forEach((value: SiteCandidate) => values.push(value));
    return values;
  }

  private static add(
    result: Map<string, SiteCandidate>,
    baseUrl: string,
    videoId: string,
    sid: string,
    title: string,
    quality: string
  ): void {
    const cleanTitle: string = title.trim();
    if (cleanTitle.length === 0) {
      return;
    }
    const key: string = `${videoId}/${sid}`;
    const candidate: SiteCandidate = {
      videoId: videoId,
      sid: sid,
      title: cleanTitle,
      quality: quality,
      qualityRank: SiteMovieSearcher.qualityRank(quality.length > 0 ? quality : cleanTitle),
      pageUrl: `${baseUrl.replace(/\/+$/, '')}/p/${videoId}/${sid}/0`
    };
    const existing: SiteCandidate | undefined = result.get(key);
    if (!existing || candidate.qualityRank > existing.qualityRank) {
      result.set(key, candidate);
    }
  }

  private static matches(title: string, query: string): boolean {
    const q: string = SiteMovieSearcher.normalize(query);
    const t: string = SiteMovieSearcher.normalize(title);
    if (q.length === 0 || t.length === 0) {
      return false;
    }
    return t === q || t.indexOf(q) >= 0 || q.indexOf(t) >= 0;
  }

  private static normalize(text: string): string {
    return text.toLowerCase()
      .replace(/[\s:：·\-—_\[\]【】()（）]/g, '')
      .replace(/^(hd|4k|1080p|720p|蓝光|超清|高清|中字)/, '')
      .trim();
  }

  /** 画质排序：4K > 1080P/蓝光 > HD > 720P > 标清 > 未知。 */
  static qualityRank(text: string): number {
    const value: string = text.toUpperCase();
    if (value.indexOf('4K') >= 0 || value.indexOf('2160') >= 0 || value.indexOf('UHD') >= 0) {
      return 40;
    }
    if (value.indexOf('1080') >= 0 || value.indexOf('蓝光') >= 0 || value.indexOf('BD') >= 0) {
      return 30;
    }
    if (value.indexOf('HD') >= 0 || value.indexOf('高清') >= 0) {
      return 20;
    }
    if (value.indexOf('720') >= 0) {
      return 15;
    }
    if (value.indexOf('标清') >= 0 || value.indexOf('SD') >= 0) {
      return 10;
    }
    return 0;
  }
}
