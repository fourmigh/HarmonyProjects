/**
 * 播放器标题栏等浮层的透明度，0~1；底部导航栏与播放器标题栏共用一个设置值。
 * 用 AppStorage 传递，播放中调整立即生效。
 */
export class PlayerOverlaySettings {
  static readonly KEY_ALPHA: string = 'player.overlayAlpha';
  static readonly DEFAULT_ALPHA: number = 0.82;

  static update(alpha: number): void {
    const value: number = alpha < 0 ? 0 : (alpha > 1 ? 1 : alpha);
    AppStorage.setOrCreate(PlayerOverlaySettings.KEY_ALPHA, value);
  }

  static current(): number {
    const value: number | undefined = AppStorage.get<number>(PlayerOverlaySettings.KEY_ALPHA);
    return value === undefined ? PlayerOverlaySettings.DEFAULT_ALPHA : value;
  }
}
