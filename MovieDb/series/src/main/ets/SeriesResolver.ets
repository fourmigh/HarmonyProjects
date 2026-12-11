import { common } from '@kit.AbilityKit';
import { Series, SeriesMovie } from './Models';
import { TmdbClient } from './TmdbClient';
import { SeriesStore } from './SeriesStore';

/** 标题 -> 系列：本地缓存优先，未命中查 TMDb 并缓存。 */
export class SeriesResolver {
  private store: SeriesStore;
  private client: TmdbClient;

  constructor(context: common.Context, apiKey: string) {
    this.store = new SeriesStore(context);
    this.client = new TmdbClient(apiKey);
  }

  async resolve(title: string): Promise<Series | null> {
    const cleaned: string = this.cleanTitle(title);
    if (cleaned.length === 0) {
      return null;
    }
    const cached: Series | null = this.store.load(cleaned);
    if (cached) {
      return cached;
    }
    const movieId: number | null = await this.client.searchMovie(cleaned);
    if (movieId === null) {
      return null;
    }
    const col = await this.client.collectionId(movieId);
    if (!col) {
      return null;
    }
    const movies: SeriesMovie[] = await this.client.collection(col.id);
    if (movies.length < 2) {
      return null;
    }
    const series: Series = {
      tmdbId: col.id,
      name: col.name,
      movies: movies
    };
    this.store.save(cleaned, series);
    return series;
  }

  /** 去掉括号、分辨率、画质、解说等噪声，保留主片名。 */
  cleanTitle(title: string): string {
    let value: string = title.trim();
    value = value.replace(/\s*（[^）]*）/g, '');
    value = value.replace(/\s*\([^)]*\)/g, '');
    value = value.replace(/(高清|超清|蓝光|HD中字|HD|中字|无删减|未删减|完整版|4K|1080[Pp]|720[Pp]).*$/, '');
    value = value.replace(/(解说|预告|花絮).*$/, '');
    return value.trim();
  }
}
