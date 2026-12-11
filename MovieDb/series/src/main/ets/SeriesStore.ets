import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Series } from './Models';

const PREFS_NAME: string = 'movie_series';

/** 标题 -> 系列的本地缓存，用 preferences + JSON。 */
export class SeriesStore {
  private store: preferences.Preferences;

  constructor(context: common.Context) {
    this.store = preferences.getPreferencesSync(context, { name: PREFS_NAME });
  }

  load(title: string): Series | null {
    const raw: string = this.store.getSync(title, '') as string;
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as Series;
    } catch (e) {
      return null;
    }
  }

  save(title: string, series: Series): void {
    try {
      this.store.putSync(title, JSON.stringify(series));
      this.store.flush();
    } catch (e) {
      // 忽略缓存写入失败
    }
  }
}
