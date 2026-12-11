import { http } from '@kit.NetworkKit';
import { Series, SeriesMovie } from './Models';

interface TmdbSearchItem {
  id: number;
}

interface TmdbSearchResponse {
  results: TmdbSearchItem[];
}

interface TmdbCollectionRef {
  id: number;
  name: string;
}

interface TmdbMovieDetail {
  belongs_to_collection?: TmdbCollectionRef;
}

interface TmdbCollectionPart {
  id: number;
  title: string;
  original_title: string;
  release_date: string;
}

interface TmdbCollectionResponse {
  id: number;
  name: string;
  parts: TmdbCollectionPart[];
}

/** TMDb API 客户端，使用国内可直连的短域名 api.tmdb.org。 */
export class TmdbClient {
  private apiKey: string;
  private baseUrl: string;

  constructor(apiKey: string, baseUrl: string = 'https://api.tmdb.org') {
    this.apiKey = apiKey;
    this.baseUrl = baseUrl;
  }

  async searchMovie(title: string): Promise<number | null> {
    const url: string = this.build('/3/search/movie', `query=${encodeURIComponent(title)}&language=zh-CN`);
    const text: string = await this.get(url);
    if (text.length === 0) {
      return null;
    }
    try {
      const json: TmdbSearchResponse = JSON.parse(text) as TmdbSearchResponse;
      if (!json.results || json.results.length === 0) {
        return null;
      }
      const id: number = json.results[0].id;
      return id > 0 ? id : null;
    } catch (e) {
      return null;
    }
  }

  /** 返回 (合集 id, 合集名)；电影不属于任何系列时返回 null。 */
  async collectionId(movieId: number): Promise<TmdbCollectionRef | null> {
    const url: string = this.build(`/3/movie/${movieId}`, 'language=zh-CN');
    const text: string = await this.get(url);
    if (text.length === 0) {
      return null;
    }
    try {
      const json: TmdbMovieDetail = JSON.parse(text) as TmdbMovieDetail;
      const col: TmdbCollectionRef | undefined = json.belongs_to_collection;
      if (!col || col.id <= 0) {
        return null;
      }
      return col;
    } catch (e) {
      return null;
    }
  }

  async collection(id: number): Promise<SeriesMovie[]> {
    const url: string = this.build(`/3/collection/${id}`, 'language=zh-CN');
    const text: string = await this.get(url);
    const result: SeriesMovie[] = [];
    if (text.length === 0) {
      return result;
    }
    try {
      const json: TmdbCollectionResponse = JSON.parse(text) as TmdbCollectionResponse;
      const parts: TmdbCollectionPart[] = json.parts ?? [];
      for (let i = 0; i < parts.length; i++) {
        const item: TmdbCollectionPart = parts[i];
        result.push({
          tmdbId: item.id,
          title: item.title ?? '',
          originalTitle: item.original_title ?? '',
          year: (item.release_date ?? '').substring(0, 4)
        });
      }
    } catch (e) {
      return [];
    }
    return result;
  }

  private build(path: string, query: string): string {
    return `${this.baseUrl}${path}?${query}&api_key=${this.apiKey}`;
  }

  private async get(url: string): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 8000,
        header: {
          'User-Agent': 'MovieDb/1.0'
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
