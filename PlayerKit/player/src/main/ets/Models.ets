/** 播放器类型。对照 Android 的 web / media3 / external。 */
export class PlayerType {
  static readonly WEB: string = 'web';
  static readonly AVPLAYER: string = 'avplayer';
  static readonly EXTERNAL: string = 'external';

  static fromStored(value: string | null): string {
    if (value === PlayerType.WEB || value === PlayerType.EXTERNAL) {
      return value;
    }
    return PlayerType.AVPLAYER;
  }

  static label(type: string): string {
    if (type === PlayerType.WEB) {
      return 'App 内';
    }
    if (type === PlayerType.EXTERNAL) {
      return '外部播放器';
    }
    return 'AVPlayer';
  }
}

/** 播放器播放列表里的一集。 */
export interface PlayerEpisode {
  /** 历史记录 key；系列电影里同一部历史共用同一个 key。 */
  historyKey: string;
  /** 集 key。 */
  episodeKey: string;
  /** 集显示名。 */
  episodeName: string;
  /** m3u8 地址。 */
  url: string;
  /** 播放页地址，用于历史续播。 */
  pageUrl: string;
  /** 起始播放位置（毫秒）。 */
  positionMs: number;
}

/** 播放方式菜单的一项。 */
export interface PlaybackChoice {
  player: string;
  label: string;
}
