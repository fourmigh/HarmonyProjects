/** 一条可用的视频源（线路）。 */
export interface EpisodeSource {
  sid: string;
  videoUrl: string;
}

/** 单集播放进度与可用源。 */
export interface EpisodeProgress {
  positionMs: number;
  durationMs: number;
  updatedAt: number;
  episodeName: string;
  url: string;
  videoUrl: string;
  lastPlayer: string;
  sources: EpisodeSource[];
  /** 系列电影内的上映顺序；普通剧集为 0。 */
  order: number;
  /** 站点源已经验证失效。 */
  sourceInvalid: boolean;
  /** 站点画质排序，4K 最高；普通剧集为 0。 */
  qualityRank: number;
}

/** 观看历史条目。key 用于同一影片去重，url 用于继续观看。 */
export interface HistoryEntry {
  key: string;
  title: string;
  url: string;
  updatedAt: number;
  episodeName: string;
  positionMs: number;
  durationMs: number;
  episodeKey: string;
  episodes: Record<string, EpisodeProgress>;
  videoUrl: string;
  lastPlayer: string;
  seriesId: number;
  seriesName: string;
  /** 系列内顺序（按上映顺序），普通条目为 0。 */
  seriesOrder: number;
}

/** 创建一条空的历史进度。 */
export function newEpisodeProgress(episodeName: string = '', url: string = ''): EpisodeProgress {
  return {
    positionMs: 0,
    durationMs: 0,
    updatedAt: Date.now(),
    episodeName: episodeName,
    url: url,
    videoUrl: '',
    lastPlayer: 'web',
    sources: [],
    order: 0,
    sourceInvalid: false,
    qualityRank: 0
  };
}

/** 复制一条历史进度。 */
export function copyEpisodeProgress(p: EpisodeProgress): EpisodeProgress {
  return {
    positionMs: p.positionMs,
    durationMs: p.durationMs,
    updatedAt: p.updatedAt,
    episodeName: p.episodeName,
    url: p.url,
    videoUrl: p.videoUrl,
    lastPlayer: p.lastPlayer,
    sources: p.sources.slice(),
    order: p.order,
    sourceInvalid: p.sourceInvalid,
    qualityRank: p.qualityRank
  };
}
