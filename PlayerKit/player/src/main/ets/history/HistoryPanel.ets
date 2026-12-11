
import { MultiProgressBar, ProgressLayer } from '@caojun/widgets-multi-progress';
import { blend } from '@caojun/widgets-theme';
import { EpisodeProgress, HistoryEntry } from './HistoryEntry';
import { DownloadState } from '../PlayerDownloads';

/** 历史面板下载状态回调。 */
export interface DownloadLookup {
  progress: (url: string) => number;
  state: (url: string) => string;
  error: (url: string) => string;
}

function episodeOrderKey(key: string, progress: EpisodeProgress): number {
  // 先按集名里的数字排序（集 key 是站点内部 ID，不是集号）
  const match: RegExpExecArray | null = /(\d+)/.exec(progress.episodeName);
  if (match && match.length > 1) {
    const value: number = parseInt(match[1], 10);
    if (isFinite(value)) {
      return value;
    }
  }
  const fallback: number = parseInt(key, 10);
  if (fallback > 0) {
    return fallback;
  }
  return 999999;
}

function episodeOrder(entry: HistoryEntry): string[] {
  const keys: string[] = Object.keys(entry.episodes);
  const series: boolean = entry.seriesId > 0;
  keys.sort((a: string, b: string) => {
    const pa: EpisodeProgress | undefined = entry.episodes[a];
    const pb: EpisodeProgress | undefined = entry.episodes[b];
    if (!pa || !pb) {
      return 0;
    }
    if (series) {
      return pa.order - pb.order;
    }
    return episodeOrderKey(a, pa) - episodeOrderKey(b, pb);
  });
  return keys;
}

function episodeLabel(entry: HistoryEntry, key: string, index: number): string {
  const progress: EpisodeProgress | undefined = entry.episodes[key];
  if (progress && progress.episodeName.length > 0) {
    return progress.episodeName;
  }
  return entry.seriesId > 0 ? `第 ${index + 1} 部` : `第 ${key} 集`;
}

function timeAgo(timestamp: number): string {
  const diff: number = Date.now() - timestamp;
  if (diff < 60000) {
    return '刚刚';
  }
  if (diff < 3600000) {
    return `${Math.floor(diff / 60000)} 分钟前`;
  }
  if (diff < 86400000) {
    return `${Math.floor(diff / 3600000)} 小时前`;
  }
  return `${Math.floor(diff / 86400000)} 天前`;
}

/**
 * 观看历史列表（对应 Android 的 HistoryPanel）：
 * 每部剧一条记录，展开显示所有集；同一条进度条上浅色是下载进度、实色是观看进度。
 */
@Component
export struct HistoryPanel {
  @Prop entries: HistoryEntry[] = [];
  /** 宿主在下载状态变化时递增，用于刷新。 */
  @Prop revision: number = 0;
  expandedKey: string = '';
  /** 是否展示下载操作（设置页里隐藏）。 */
  showActions: boolean = true;
  onOpen: (entry: HistoryEntry) => void = () => {
  };
  onLongPress: (entry: HistoryEntry) => void = () => {
  };
  onOpenEpisode: (entry: HistoryEntry, episodeKey: string) => void = () => {
  };
  onDownloadEpisode: (entry: HistoryEntry, episodeKey: string) => void = () => {
  };
  onPauseDownload: (entry: HistoryEntry, episodeKey: string) => void = () => {
  };
  onResumeDownload: (entry: HistoryEntry, episodeKey: string) => void = () => {
  };
  onRemoveDownload: (entry: HistoryEntry, episodeKey: string) => void = () => {
  };
  onRemove: (entry: HistoryEntry) => void = () => {
  };
  onClear: () => void = () => {
  };
  lookup: DownloadLookup = {
    progress: (url: string) => 0,
    state: (url: string) => '',
    error: (url: string) => ''
  };
  @State private expanded: string = '';
  @StorageProp('widget.accent') accent: string = '#FF7A45';
  @StorageProp('app.surface') surface: string = '#16161C';
  @StorageProp('app.surfaceVariant') surfaceVariant: string = '#23232B';
  @StorageProp('app.onBackground') onBackground: string = '#E8E8EE';
  @StorageProp('app.onSurfaceVariant') onSurfaceVariant: string = '#A9ADB8';

  build() {
    Column() {
      Row() {
        Text('观看历史').fontSize(16).fontColor(this.onBackground).layoutWeight(1)
        if (this.entries.length > 0 && this.showActions) {
          Text('清空').fontSize(13).fontColor(this.onSurfaceVariant).onClick(() => this.onClear())
        }
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 8, bottom: 8 })

      if (this.entries.length === 0) {
        Column() {
          Text('还没有观看记录').fontSize(13).fontColor(this.onSurfaceVariant)
          Text('打开任意一部影片后会自动记录').fontSize(11).fontColor(this.onSurfaceVariant).margin({ top: 6 })
        }
        .width('100%')
        .padding({ top: 40, bottom: 40 })
      }

      List({ space: 8 }) {
        ForEach(this.entries, (entry: HistoryEntry) => {
          ListItem() {
            Column() {
              Row() {
                Column() {
                  Text(entry.title)
                    .fontSize(14)
                    .fontColor(this.onBackground)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${timeAgo(entry.updatedAt)} · ${entry.episodeName.length > 0 ? entry.episodeName : '未开始'}`)
                    .fontSize(11)
                    .fontColor(this.onSurfaceVariant)
                    .maxLines(1)
                    .margin({ top: 3 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (this.showActions) {
                  Text('下载')
                    .fontSize(12)
                    .fontColor(this.accent)
                    .padding(6)
                    .onClick(() => this.onDownloadEpisode(entry, this.currentEpisodeKey(entry)))
                }
                Text(this.expanded === entry.key ? '▾' : '▸')
                  .fontSize(14)
                  .fontColor(this.onSurfaceVariant)
                  .padding(6)
                  .onClick(() => {
                    this.expanded = this.expanded === entry.key ? '' : entry.key;
                  })
              }
              .width('100%')

              MultiProgressBar({
                layers: this.progressLayers(entry),
                trackColor: this.surfaceVariant,
                barHeight: 3
              })
                .margin({ top: 8 })

              if (this.expanded === entry.key) {
                Column() {
                  ForEach(episodeOrder(entry), (episodeKey: string, index: number) => {
                    this.episodeRow(entry, episodeKey, index)
                  }, (episodeKey: string) => `${entry.key}-${episodeKey}`)
                }
                .width('100%')
                .margin({ top: 8 })
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.surface)
            .borderRadius(10)
            .onClick(() => this.onOpen(entry))
            .gesture(LongPressGesture().onAction(() => this.onLongPress(entry)))
          }
        }, (entry: HistoryEntry) => `${entry.key}-${entry.updatedAt}-${this.revision}`)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  private currentEpisodeKey(entry: HistoryEntry): string {
    if (entry.episodeKey.length > 0) {
      return entry.episodeKey;
    }
    const keys: string[] = episodeOrder(entry);
    return keys.length > 0 ? keys[0] : '0';
  }

  private progressLayers(entry: HistoryEntry): ProgressLayer[] {
    const key: string = this.currentEpisodeKey(entry);
    const progress: EpisodeProgress | undefined = entry.episodes[key];
    const watch: number = progress && progress.durationMs > 0 ? progress.positionMs / progress.durationMs : 0;
    const url: string = progress ? progress.videoUrl : entry.videoUrl;
    const download: number = this.lookup.progress(url);
    return [
      { fraction: download, color: blend(this.accent, 0.45, this.surfaceVariant) },
      { fraction: watch, color: this.accent }
    ];
  }

  @Builder
  episodeRow(entry: HistoryEntry, episodeKey: string, index: number) {
    Row() {
      Text(episodeLabel(entry, episodeKey, index))
        .fontSize(13)
        .fontColor(episodeKey === entry.episodeKey ? this.accent : this.onBackground)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (this.lookup.state(this.episodeUrl(entry, episodeKey)) === DownloadState.FAILED) {
        Text(this.lookup.error(this.episodeUrl(entry, episodeKey)))
          .fontSize(10)
          .fontColor('#FF8080')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ right: 6 })
      }

      if (episodeKey === entry.episodeKey) {
        Text('⏱').fontSize(11).fontColor(this.accent).margin({ right: 6 })
      }

      if (this.showActions) {
        Text(this.actionLabel(entry, episodeKey))
          .fontSize(11)
          .fontColor(this.accent)
          .padding({ left: 6, right: 6, top: 4, bottom: 4 })
          .onClick(() => this.onEpisodeAction(entry, episodeKey))
      }
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .borderRadius(6)
    .backgroundColor(this.surfaceVariant)
    .margin({ bottom: 6 })
    .onClick(() => this.onOpenEpisode(entry, episodeKey))
  }

  private episodeUrl(entry: HistoryEntry, episodeKey: string): string {
    const progress: EpisodeProgress | undefined = entry.episodes[episodeKey];
    return progress && progress.videoUrl.length > 0 ? progress.videoUrl : '';
  }

  private actionLabel(entry: HistoryEntry, episodeKey: string): string {
    const state: string = this.lookup.state(this.episodeUrl(entry, episodeKey));
    if (state === DownloadState.COMPLETED) {
      return '删除';
    }
    if (state === DownloadState.DOWNLOADING || state === DownloadState.QUEUED) {
      return '暂停';
    }
    if (state === DownloadState.PAUSED) {
      return '继续';
    }
    if (state === DownloadState.FAILED) {
      return '重试';
    }
    return '下载';
  }

  private onEpisodeAction(entry: HistoryEntry, episodeKey: string): void {
    const state: string = this.lookup.state(this.episodeUrl(entry, episodeKey));
    if (state === DownloadState.COMPLETED) {
      this.onRemoveDownload(entry, episodeKey);
    } else if (state === DownloadState.DOWNLOADING || state === DownloadState.QUEUED) {
      this.onPauseDownload(entry, episodeKey);
    } else if (state === DownloadState.PAUSED || state === DownloadState.FAILED) {
      this.onResumeDownload(entry, episodeKey);
    } else {
      this.onDownloadEpisode(entry, episodeKey);
    }
  }
}
