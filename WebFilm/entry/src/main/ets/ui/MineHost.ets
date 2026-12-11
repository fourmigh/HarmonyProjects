import { BrowserController } from '../web/BrowserController';
import { HistoryEntry } from '@caojun/player';

/** 「我的」页回调。 */
export interface MineCallbacks {
  onOpenHistory: (entry: HistoryEntry) => void;
  onLongPressHistory: (entry: HistoryEntry) => void;
  onOpenEpisode: (entry: HistoryEntry, episodeKey: string) => void;
  onDownloadEpisode: (entry: HistoryEntry, episodeKey: string) => void;
  onPauseDownload: (entry: HistoryEntry, episodeKey: string) => void;
  onResumeDownload: (entry: HistoryEntry, episodeKey: string) => void;
  onRemoveDownload: (entry: HistoryEntry, episodeKey: string) => void;
  onRemoveHistory: (entry: HistoryEntry) => void;
  onClearHistory: () => void;
  onOpenPath: (path: string) => void;
  onOpenAvSettings: () => void;
  onOpenGestureSettings: () => void;
  onChanged: () => void;
}

/**
 * 宿主与「我的」页之间的桥。
 * ArkUI 自定义组件的普通对象属性必须初始化，这里用一个静态 holder
 * 代替直接传参，避免 `controller` / `callbacks` 的初始化检查。
 */
export class MineHost {
  static controller: BrowserController | null = null;
  static callbacks: MineCallbacks | null = null;
}
