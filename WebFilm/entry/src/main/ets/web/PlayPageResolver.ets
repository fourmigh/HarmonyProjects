import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

/**
 * 不经过 WebView，直接请求播放页 HTML，从 `temLineList` 里解析 m3u8。
 *
 * 页面里的 `file` 字段形如 `58jaHR0cHM6...`：
 * 随机前缀 + Base64(URL 编码后的地址)，与 [PageInjector.EXTRACT_LINES_JS] 的解码方式一致。
 */
export class PlayPageResolver {
  private static readonly UA: string =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  /** 由 videoId + sid 拼出默认播放页 `/p/{videoId}/{sid}/0` 并解析。 */
  static async resolveById(baseUrl: string, videoId: string, sid: string): Promise<string> {
    if (videoId.length === 0 || sid.length === 0) {
      return '';
    }
    return PlayPageResolver.resolve(`${baseUrl.replace(/\/+$/, '')}/p/${videoId}/${sid}/0`);
  }

  /** 请求播放页并解析 m3u8。 */
  static async resolve(pageUrl: string): Promise<string> {
    if (pageUrl.length === 0) {
      return '';
    }
    const html: string = await PlayPageResolver.fetch(pageUrl);
    if (html.length === 0) {
      return '';
    }
    return PlayPageResolver.parse(html);
  }

  /** 快速验证 m3u8 是否可访问：状态 200/206，且内容是 HLS 清单。 */
  static async isPlayable(url: string, referer: string): Promise<boolean> {
    if (url.length === 0) {
      return false;
    }
    const request: http.HttpRequest = http.createHttp();
    try {
      const header: Record<string, string> = {
        'User-Agent': PlayPageResolver.UA,
        'Range': 'bytes=0-31'
      };
      if (referer.length > 0) {
        header['Referer'] = referer;
      }
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 5000,
        readTimeout: 5000,
        expectDataType: http.HttpDataType.STRING,
        header: header
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return false;
      }
      const text: string = String(response.result).replace(/^\uFEFF/, '').trim();
      return text.startsWith('#EXTM3U');
    } catch (e) {
      return false;
    } finally {
      request.destroy();
    }
  }

  static parse(html: string): string {
    const start: number = html.indexOf('temLineList');
    if (start >= 0) {
      let end: number = html.indexOf('];', start);
      if (end < 0) {
        end = html.length;
      }
      const block: string = html.substring(start, end);
      const match: RegExpMatchArray | null = block.match(/"file"\s*:\s*"([^"]+)"/);
      if (match && match.length > 1) {
        const url: string = PlayPageResolver.decode(match[1]);
        if (/^https?:\/\//i.test(url)) {
          return url;
        }
      }
    }
    // 兜底：temPlayRenderCode 里的 iframe url 参数。
    const fallback: RegExpMatchArray | null = html.match(/url=([^'"&\s]+)/);
    if (fallback && fallback.length > 1) {
      let url: string = '';
      try {
        url = decodeURIComponent(fallback[1]);
      } catch (e) {
        url = fallback[1];
      }
      if (/^https?:\/\//i.test(url)) {
        return url;
      }
    }
    return '';
  }

  private static decode(raw: string): string {
    if (raw.length === 0) {
      return '';
    }
    // 前缀长度不固定，从 URL 编码后的 https 开头找起（aHR0cHM6...）。
    const start: number = raw.indexOf('aHR0');
    const body: string = start >= 0 ? raw.substring(start) : raw;
    try {
      const helper: util.Base64Helper = new util.Base64Helper();
      const bytes: Uint8Array = helper.decodeSync(body);
      let text: string = '';
      for (let i = 0; i < bytes.length; i++) {
        text += String.fromCharCode(bytes[i]);
      }
      try {
        return decodeURIComponent(text);
      } catch (e) {
        return text;
      }
    } catch (e) {
      return '';
    }
  }

  private static async fetch(pageUrl: string): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(pageUrl, {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 8000,
        expectDataType: http.HttpDataType.STRING,
        header: {
          'User-Agent': PlayPageResolver.UA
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
}
