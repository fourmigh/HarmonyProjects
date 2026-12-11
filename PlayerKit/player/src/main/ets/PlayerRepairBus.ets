/** 源失效修复请求：宿主收到后重新搜索、验证并替换历史源。 */
export interface PlayerRepairListener {
  repair: (historyKey: string, episodeKey: string, title: string) => void;
}

/** 让宿主在源失效/下载失败时重新搜索并替换，PlayerKit 不直接依赖站点。 */
export class PlayerRepairBus {
  private static listener: PlayerRepairListener | null = null;

  static register(listener: PlayerRepairListener): void {
    PlayerRepairBus.listener = listener;
  }

  static unregister(): void {
    PlayerRepairBus.listener = null;
  }

  static requestRepair(historyKey: string, episodeKey: string, title: string): void {
    const listener = PlayerRepairBus.listener;
    if (listener) {
      listener.repair(historyKey, episodeKey, title);
    }
  }
}
