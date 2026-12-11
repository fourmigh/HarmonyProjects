/** 播放进度回传宿主的监听器。 */
export interface PlayerProgressListener {
  /** 播放进度变化（毫秒）。 */
  onProgress: (historyKey: string, episodeKey: string, positionMs: number, durationMs: number) => void;

  /** 播放器切集。 */
  onEpisodeChanged?: (historyKey: string, episodeKey: string, episodeName: string) => void;

  /** 播放结束。 */
  onCompleted?: (historyKey: string, episodeKey: string) => void;
}

/** 播放进度总线：PlayerKit 不直接依赖宿主，宿主注册监听器接收进度。 */
export class PlayerProgressBus {
  private static listener: PlayerProgressListener | null = null;

  static register(listener: PlayerProgressListener): void {
    PlayerProgressBus.listener = listener;
  }

  static unregister(): void {
    PlayerProgressBus.listener = null;
  }

  static progress(historyKey: string, episodeKey: string, positionMs: number, durationMs: number): void {
    const listener = PlayerProgressBus.listener;
    if (listener) {
      listener.onProgress(historyKey, episodeKey, positionMs, durationMs);
    }
  }

  static episodeChanged(historyKey: string, episodeKey: string, episodeName: string): void {
    const listener = PlayerProgressBus.listener;
    if (listener && listener.onEpisodeChanged) {
      listener.onEpisodeChanged(historyKey, episodeKey, episodeName);
    }
  }

  static completed(historyKey: string, episodeKey: string): void {
    const listener = PlayerProgressBus.listener;
    if (listener && listener.onCompleted) {
      listener.onCompleted(historyKey, episodeKey);
    }
  }
}
