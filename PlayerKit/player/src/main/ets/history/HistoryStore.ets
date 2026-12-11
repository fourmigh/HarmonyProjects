import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { copyEpisodeProgress, EpisodeProgress, HistoryEntry, newEpisodeProgress } from './HistoryEntry';

/** 预填集：第一次打开播放页时，把当前线路的所有集写进历史。 */
export interface EpisodeSeed {
  id: string;
  name: string;
  videoUrl: string;
}

export interface SeriesEpisodeInfo {
  episodeKey: string;
  episodeName: string;
  videoUrl: string;
  qualityRank: number;
  order: number;
  sid: string;
}

/** 观看历史存储：preferences + JSON，最多 100 条。 */
export class HistoryStore {
  static readonly PREFS_NAME: string = 'player_history';
  private static readonly KEY: string = 'history';
  private static readonly MAX_ENTRIES: number = 100;

  private store: preferences.Preferences;

  constructor(context: common.Context) {
    this.store = preferences.getPreferencesSync(context, { name: HistoryStore.PREFS_NAME });
  }

  load(): HistoryEntry[] {
    const raw: string = this.store.getSync(HistoryStore.KEY, '') as string;
    if (raw.length === 0) {
      return [];
    }
    let entries: HistoryEntry[] = [];
    try {
      entries = JSON.parse(raw) as HistoryEntry[];
    } catch (e) {
      return [];
    }
    if (!Array.isArray(entries)) {
      return [];
    }
    for (let i = 0; i < entries.length; i++) {
      entries[i] = this.normalize(entries[i]);
    }
    entries.sort((a: HistoryEntry, b: HistoryEntry) => b.updatedAt - a.updatedAt);
    return entries;
  }

  private normalize(entry: HistoryEntry): HistoryEntry {
    const episodes: Record<string, EpisodeProgress> = entry.episodes ?? {};
    const keys: string[] = Object.keys(episodes);
    for (let i = 0; i < keys.length; i++) {
      const p: EpisodeProgress = episodes[keys[i]];
      episodes[keys[i]] = {
        positionMs: p.positionMs ?? 0,
        durationMs: p.durationMs ?? 0,
        updatedAt: p.updatedAt ?? 0,
        episodeName: p.episodeName ?? '',
        url: p.url ?? '',
        videoUrl: p.videoUrl ?? '',
        lastPlayer: p.lastPlayer ?? 'web',
        sources: p.sources ?? [],
        order: p.order ?? 0,
        sourceInvalid: p.sourceInvalid ?? false,
        qualityRank: p.qualityRank ?? 0
      };
    }
    return {
      key: entry.key ?? '',
      title: entry.title ?? '',
      url: entry.url ?? '',
      updatedAt: entry.updatedAt ?? 0,
      episodeName: entry.episodeName ?? '',
      positionMs: entry.positionMs ?? 0,
      durationMs: entry.durationMs ?? 0,
      episodeKey: entry.episodeKey ?? '',
      episodes: episodes,
      videoUrl: entry.videoUrl ?? '',
      lastPlayer: entry.lastPlayer ?? 'web',
      seriesId: entry.seriesId ?? 0,
      seriesName: entry.seriesName ?? '',
      seriesOrder: entry.seriesOrder ?? 0
    };
  }

  save(entries: HistoryEntry[]): void {
    const list: HistoryEntry[] = entries.slice(0, HistoryStore.MAX_ENTRIES);
    this.store.putSync(HistoryStore.KEY, JSON.stringify(list));
    this.store.flush();
  }

  record(entry: HistoryEntry): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === entry.key);
    if (index >= 0) {
      entries.splice(index, 1);
    }
    entries.unshift(entry);
    this.save(entries);
  }

  progressOf(key: string, episodeKey: string): EpisodeProgress | null {
    const entry: HistoryEntry | undefined = this.load().find((item: HistoryEntry) => item.key === key);
    if (!entry) {
      return null;
    }
    const progress: EpisodeProgress | undefined = entry.episodes[episodeKey];
    return progress ? progress : null;
  }

  updateProgress(
    key: string,
    episodeKey: string,
    positionMs: number,
    durationMs: number,
    episodeName: string
  ): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const entry: HistoryEntry = entries[index];
    const existing: EpisodeProgress | undefined = entry.episodes[episodeKey];
    const progress: EpisodeProgress = existing ? copyEpisodeProgress(existing) : newEpisodeProgress(episodeName);
    progress.positionMs = positionMs;
    progress.durationMs = durationMs;
    progress.updatedAt = Date.now();
    if (episodeName.length > 0) {
      progress.episodeName = episodeName;
    }
    entry.episodes[episodeKey] = progress;
    entry.episodeKey = episodeKey;
    if (episodeName.length > 0) {
      entry.episodeName = episodeName;
    }
    entry.positionMs = positionMs;
    entry.durationMs = durationMs;
    entry.updatedAt = Date.now();
    this.save(entries);
  }

  setCurrentEpisode(key: string, episodeKey: string, episodeName: string): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const entry: HistoryEntry = entries[index];
    const progress: EpisodeProgress | undefined = entry.episodes[episodeKey];
    entry.episodeKey = episodeKey;
    entry.episodeName = episodeName;
    entry.positionMs = progress ? progress.positionMs : 0;
    entry.durationMs = progress ? progress.durationMs : 0;
    entry.updatedAt = Date.now();
    this.save(entries);
  }

  updatePage(key: string, url: string, episodeKey: string, episodeName: string): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const entry: HistoryEntry = entries[index];
    entry.url = url;
    entry.episodeKey = episodeKey;
    if (episodeName.length > 0) {
      entry.episodeName = episodeName;
    }
    entry.updatedAt = Date.now();
    const progress: EpisodeProgress | undefined = entry.episodes[episodeKey];
    if (progress && url.length > 0) {
      progress.url = url;
    }
    this.save(entries);
  }

  setLastPlayer(key: string, player: string): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    entries[index].lastPlayer = player;
    entries[index].updatedAt = Date.now();
    this.save(entries);
  }

  setVideoUrl(key: string, videoUrl: string, episodeKey: string = ''): void {
    this.fillVideoUrl(key, videoUrl, episodeKey, true);
  }

  fillVideoUrl(key: string, videoUrl: string, episodeKey: string = '', override: boolean = false): void {
    if (videoUrl.length === 0) {
      return;
    }
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const entry: HistoryEntry = entries[index];
    const targetKey: string = episodeKey.length > 0 ? episodeKey : entry.episodeKey;
    if (targetKey.length > 0) {
      const progress: EpisodeProgress | undefined = entry.episodes[targetKey];
      if (progress) {
        if (override || progress.videoUrl.length === 0) {
          progress.videoUrl = videoUrl;
        }
      } else {
        const created: EpisodeProgress = newEpisodeProgress(entry.episodeName);
        created.videoUrl = videoUrl;
        entry.episodes[targetKey] = created;
      }
    }
    if (override || entry.videoUrl.length === 0) {
      entry.videoUrl = videoUrl;
    }
    this.save(entries);
  }

  remove(key: string): void {
    const entries: HistoryEntry[] = this.load().filter((item: HistoryEntry) => item.key !== key);
    this.save(entries);
  }

  clear(): void {
    this.save([]);
  }

  /** 第一次打开播放页时自动预填当前线路的所有集。 */
  seedEpisodes(key: string, title: string, pageUrl: string, sid: string, seeds: EpisodeSeed[]): void {
    if (seeds.length === 0) {
      return;
    }
    const entries: HistoryEntry[] = this.load();
    let index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const entry: HistoryEntry = entries[index];
    for (let i = 0; i < seeds.length; i++) {
      const seed: EpisodeSeed = seeds[i];
      const existing: EpisodeProgress | undefined = entry.episodes[seed.id];
      if (existing) {
        if (existing.videoUrl.length === 0) {
          existing.videoUrl = seed.videoUrl;
        }
        if (existing.episodeName.length === 0) {
          existing.episodeName = seed.name;
        }
        continue;
      }
      const created: EpisodeProgress = newEpisodeProgress(seed.name, pageUrl);
      created.videoUrl = seed.videoUrl;
      created.sources = [{ sid: sid, videoUrl: seed.videoUrl }];
      entry.episodes[seed.id] = created;
    }
    if (entry.title.length === 0) {
      entry.title = title;
    }
    this.save(entries);
  }

  removeEpisode(key: string, episodeKey: string): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const remaining: Record<string, EpisodeProgress> = {};
    const keys: string[] = Object.keys(entries[index].episodes);
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] !== episodeKey) {
        remaining[keys[i]] = entries[index].episodes[keys[i]];
      }
    }
    entries[index].episodes = remaining;
    this.save(entries);
  }

  setEpisodeInvalid(key: string, episodeKey: string, invalid: boolean): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const progress: EpisodeProgress | undefined = entries[index].episodes[episodeKey];
    if (progress) {
      progress.sourceInvalid = invalid;
      this.save(entries);
    }
  }

  /** 保留观看进度，把一集换成新的站点源。 */
  replaceEpisodeSource(
    key: string,
    episodeKey: string,
    pageUrl: string,
    videoUrl: string,
    episodeName: string,
    qualityRank: number,
    order: number
  ): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    const entry: HistoryEntry = entries[index];
    const existing: EpisodeProgress | undefined = entry.episodes[episodeKey];
    const progress: EpisodeProgress = existing ? copyEpisodeProgress(existing) : newEpisodeProgress(episodeName);
    progress.url = pageUrl;
    progress.videoUrl = videoUrl;
    progress.sourceInvalid = false;
    progress.qualityRank = qualityRank;
    progress.order = order;
    if (episodeName.length > 0) {
      progress.episodeName = episodeName;
    }
    entry.episodes[episodeKey] = progress;
    this.save(entries);
  }

  /** 写入系列信息。 */
  setSeries(key: string, seriesId: number, seriesName: string, seriesOrder: number): void {
    const entries: HistoryEntry[] = this.load();
    const index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    if (index < 0) {
      return;
    }
    entries[index].seriesId = seriesId;
    entries[index].seriesName = seriesName;
    entries[index].seriesOrder = seriesOrder;
    this.save(entries);
  }

  /** 把整个系列写成一条历史，每部电影是 episodes 里的一集。 */
  upsertSeriesEntry(
    key: string,
    title: string,
    pageUrl: string,
    seriesId: number,
    seriesName: string,
    episodes: SeriesEpisodeInfo[]
  ): void {
    const entries: HistoryEntry[] = this.load();
    let index: number = entries.findIndex((item: HistoryEntry) => item.key === key);
    let entry: HistoryEntry;
    if (index >= 0) {
      entry = entries[index];
    } else {
      entry = {
        key: key,
        title: title,
        url: pageUrl,
        updatedAt: Date.now(),
        episodeName: '',
        positionMs: 0,
        durationMs: 0,
        episodeKey: '',
        episodes: {},
        videoUrl: '',
        lastPlayer: 'web',
        seriesId: seriesId,
        seriesName: seriesName,
        seriesOrder: 0
      };
      entries.unshift(entry);
      index = 0;
    }
    entry.title = title;
    entry.seriesId = seriesId;
    entry.seriesName = seriesName;
    entry.updatedAt = Date.now();
    for (let i = 0; i < episodes.length; i++) {
      const info: SeriesEpisodeInfo = episodes[i];
      const existing: EpisodeProgress | undefined = entry.episodes[info.episodeKey];
      if (existing) {
        if (existing.videoUrl.length === 0) {
          existing.videoUrl = info.videoUrl;
        }
        existing.order = info.order;
        existing.qualityRank = info.qualityRank;
        if (existing.episodeName.length === 0) {
          existing.episodeName = info.episodeName;
        }
      } else {
        const created: EpisodeProgress = newEpisodeProgress(info.episodeName, pageUrl);
        created.videoUrl = info.videoUrl;
        created.order = info.order;
        created.qualityRank = info.qualityRank;
        created.sources = [{ sid: info.sid, videoUrl: info.videoUrl }];
        entry.episodes[info.episodeKey] = created;
      }
    }
    entries[index] = entry;
    this.save(entries);
  }
}
