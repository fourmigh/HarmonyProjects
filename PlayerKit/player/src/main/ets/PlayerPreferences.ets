import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { PlayerType } from './Models';

/**
 * 播放器设置（与 Android 版字段一一对应）。
 * 默认播放器默认是 AVPlayer，网页里点线路时使用。
 */
export class PlayerPreferences {
  static readonly PREFS_NAME: string = 'player_settings';
  static readonly KEY_DEFAULT: string = 'default_player';
  static readonly KEY_ACCENT: string = 'accent_color';
  static readonly KEY_AUTO_DOWNLOAD: string = 'auto_download_wifi';
  static readonly KEY_DOWNLOAD_MOBILE: string = 'download_mobile_data';
  static readonly KEY_SHOW_PLAY_PAUSE: string = 'show_play_pause';
  static readonly KEY_SHOW_REWIND: string = 'show_rewind';
  static readonly KEY_SHOW_FAST_FORWARD: string = 'show_fast_forward';
  static readonly KEY_SHOW_PREVIOUS: string = 'show_previous';
  static readonly KEY_SHOW_NEXT: string = 'show_next';
  static readonly KEY_SHOW_TIME: string = 'show_time';
  static readonly KEY_SHOW_PROGRESS: string = 'show_progress';
  static readonly KEY_SHOW_SUBTITLE: string = 'show_subtitle';
  static readonly KEY_SHOW_REPEAT: string = 'show_repeat';
  static readonly KEY_SHOW_SHUFFLE: string = 'show_shuffle';
  static readonly KEY_SHOW_SETTINGS: string = 'show_settings';
  static readonly KEY_SHOW_FULLSCREEN: string = 'show_fullscreen';
  static readonly KEY_SHOW_BUFFERING: string = 'show_buffering';
  static readonly KEY_GESTURE_BRIGHTNESS: string = 'gesture_brightness';
  static readonly KEY_GESTURE_VOLUME: string = 'gesture_volume';
  static readonly KEY_GESTURE_SEEK: string = 'gesture_seek';
  static readonly KEY_GESTURE_LONG_PRESS: string = 'gesture_long_press';
  static readonly KEY_GESTURE_HINT: string = 'gesture_hint';
  static readonly KEY_GESTURE_SEEK_RANGE: string = 'gesture_seek_range';
  static readonly KEY_GESTURE_LONG_PRESS_SPEED: string = 'gesture_long_press_speed';

  /** 默认橙色 #FF7A45。 */
  static readonly DEFAULT_ACCENT: string = '#FF7A45';

  private store: preferences.Preferences;

  constructor(context: common.Context) {
    this.store = preferences.getPreferencesSync(context, { name: PlayerPreferences.PREFS_NAME });
  }

  private stringValue(key: string, def: string): string {
    return this.store.getSync(key, def) as string;
  }

  private booleanValue(key: string, def: boolean): boolean {
    return this.store.getSync(key, def) as boolean;
  }

  private numberValue(key: string, def: number): number {
    return this.store.getSync(key, def) as number;
  }

  private put(key: string, value: string | boolean | number): void {
    this.store.putSync(key, value);
    this.store.flush();
  }

  getDefaultPlayer(): string {
    return PlayerType.fromStored(this.stringValue(PlayerPreferences.KEY_DEFAULT, ''));
  }

  setDefaultPlayer(value: string): void {
    this.put(PlayerPreferences.KEY_DEFAULT, value);
  }

  getAccentColor(): string {
    const value: string = this.stringValue(PlayerPreferences.KEY_ACCENT, PlayerPreferences.DEFAULT_ACCENT);
    return value.length > 0 ? value : PlayerPreferences.DEFAULT_ACCENT;
  }

  setAccentColor(value: string): void {
    this.put(PlayerPreferences.KEY_ACCENT, value);
  }

  getAutoDownloadOnWifi(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_AUTO_DOWNLOAD, true);
  }

  setAutoDownloadOnWifi(value: boolean): void {
    this.put(PlayerPreferences.KEY_AUTO_DOWNLOAD, value);
  }

  getDownloadOnMobileData(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_DOWNLOAD_MOBILE, false);
  }

  setDownloadOnMobileData(value: boolean): void {
    this.put(PlayerPreferences.KEY_DOWNLOAD_MOBILE, value);
  }

  isControlVisible(key: string, def: boolean): boolean {
    return this.booleanValue(key, def);
  }

  setControlVisible(key: string, value: boolean): void {
    this.put(key, value);
  }

  getGestureBrightness(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_GESTURE_BRIGHTNESS, true);
  }

  setGestureBrightness(value: boolean): void {
    this.put(PlayerPreferences.KEY_GESTURE_BRIGHTNESS, value);
  }

  getGestureVolume(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_GESTURE_VOLUME, true);
  }

  setGestureVolume(value: boolean): void {
    this.put(PlayerPreferences.KEY_GESTURE_VOLUME, value);
  }

  getGestureSeek(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_GESTURE_SEEK, true);
  }

  setGestureSeek(value: boolean): void {
    this.put(PlayerPreferences.KEY_GESTURE_SEEK, value);
  }

  getGestureLongPressSpeed(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_GESTURE_LONG_PRESS, true);
  }

  setGestureLongPressSpeed(value: boolean): void {
    this.put(PlayerPreferences.KEY_GESTURE_LONG_PRESS, value);
  }

  getGestureHint(): boolean {
    return this.booleanValue(PlayerPreferences.KEY_GESTURE_HINT, true);
  }

  setGestureHint(value: boolean): void {
    this.put(PlayerPreferences.KEY_GESTURE_HINT, value);
  }

  getSeekRangeSeconds(): number {
    return this.numberValue(PlayerPreferences.KEY_GESTURE_SEEK_RANGE, 120);
  }

  setSeekRangeSeconds(value: number): void {
    this.put(PlayerPreferences.KEY_GESTURE_SEEK_RANGE, value);
  }

  getLongPressSpeed(): number {
    return this.numberValue(PlayerPreferences.KEY_GESTURE_LONG_PRESS_SPEED, 2.0);
  }

  setLongPressSpeed(value: number): void {
    this.put(PlayerPreferences.KEY_GESTURE_LONG_PRESS_SPEED, value);
  }
}
