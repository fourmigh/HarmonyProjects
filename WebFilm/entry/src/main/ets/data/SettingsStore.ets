import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/**
 * 轻量设置存储：网站域名、广告拦截、栏目配置。
 * 域名可改，方便站点换域名时继续使用。
 */
export class SettingsStore {
  static readonly DEFAULT_BASE_URL: string = 'https://www.1cbh.cc';

  private static readonly PREFS: string = 'webfilm_settings';
  private static readonly KEY_BASE_URL: string = 'base_url';
  private static readonly KEY_AD_BLOCK: string = 'ad_block';
  private static readonly KEY_NAV_JSON: string = 'nav_json';
  private static readonly KEY_NAV_BASE: string = 'nav_base';
  private static readonly KEY_NAV_ALPHA: string = 'nav_alpha';
  private static readonly KEY_NAV_ORDER: string = 'nav_order';
  private static readonly KEY_NAV_SELECTED: string = 'nav_selected';
  private static readonly KEY_NAV_TOUCHED: string = 'nav_touched';

  private store: preferences.Preferences;

  constructor(context: common.Context) {
    this.store = preferences.getPreferencesSync(context, { name: SettingsStore.PREFS });
  }

  private put(key: string, value: string | boolean | number): void {
    this.store.putSync(key, value);
    this.store.flush();
  }

  getBaseUrl(): string {
    const value: string = this.store.getSync(SettingsStore.KEY_BASE_URL, SettingsStore.DEFAULT_BASE_URL) as string;
    return value.length > 0 ? value : SettingsStore.DEFAULT_BASE_URL;
  }

  setBaseUrl(value: string): void {
    this.put(SettingsStore.KEY_BASE_URL, value);
  }

  getAdBlockEnabled(): boolean {
    return this.store.getSync(SettingsStore.KEY_AD_BLOCK, true) as boolean;
  }

  setAdBlockEnabled(value: boolean): void {
    this.put(SettingsStore.KEY_AD_BLOCK, value);
  }

  getNavCacheJson(): string {
    return this.store.getSync(SettingsStore.KEY_NAV_JSON, '') as string;
  }

  getNavCacheBase(): string {
    return this.store.getSync(SettingsStore.KEY_NAV_BASE, '') as string;
  }

  getOverlayAlpha(): number {
    const value: number = this.store.getSync(SettingsStore.KEY_NAV_ALPHA, 0.82) as number;
    return value < 0 ? 0 : (value > 1 ? 1 : value);
  }

  setOverlayAlpha(value: number): void {
    const alpha: number = value < 0 ? 0 : (value > 1 ? 1 : value);
    this.put(SettingsStore.KEY_NAV_ALPHA, alpha);
  }

  getNavOrder(): string[] {
    return this.readArray(SettingsStore.KEY_NAV_ORDER);
  }

  getNavSelected(): string[] {
    return this.readArray(SettingsStore.KEY_NAV_SELECTED);
  }

  getNavSelectionTouched(): boolean {
    return this.store.getSync(SettingsStore.KEY_NAV_TOUCHED, false) as boolean;
  }

  setNavSelectionTouched(value: boolean): void {
    this.put(SettingsStore.KEY_NAV_TOUCHED, value);
  }

  saveNavConfig(order: string[], selected: string[]): void {
    this.put(SettingsStore.KEY_NAV_ORDER, JSON.stringify(order));
    this.put(SettingsStore.KEY_NAV_SELECTED, JSON.stringify(selected));
  }

  saveNav(baseUrl: string, json: string): void {
    this.put(SettingsStore.KEY_NAV_JSON, json);
    this.put(SettingsStore.KEY_NAV_BASE, baseUrl);
  }

  clearNav(): void {
    this.put(SettingsStore.KEY_NAV_JSON, '');
    this.put(SettingsStore.KEY_NAV_BASE, '');
    this.put(SettingsStore.KEY_NAV_ORDER, '');
    this.put(SettingsStore.KEY_NAV_SELECTED, '');
    this.put(SettingsStore.KEY_NAV_TOUCHED, false);
  }

  private readArray(key: string): string[] {
    const raw: string = this.store.getSync(key, '') as string;
    if (raw.length === 0) {
      return [];
    }
    // 新格式：JSON 数组；旧格式（以换行分隔）已因个别设备写入异常不可靠，直接丢弃
    if (raw.startsWith('[')) {
      try {
        const list: string[] = JSON.parse(raw) as string[];
        return Array.isArray(list) ? list : [];
      } catch (e) {
        return [];
      }
    }
    return [];
  }

  private split(value: string): string[] {
    if (value.length === 0) {
      return [];
    }
    return value.split('\n').filter((item: string) => item.length > 0);
  }

  /** 规范化用户输入的域名；不合法时返回空串。 */
  static normalize(raw: string): string {
    let value: string = raw.trim();
    if (value.length === 0) {
      return '';
    }
    if (!/^https?:\/\//i.test(value)) {
      value = `https://${value}`;
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    const match: RegExpMatchArray | null = value.match(/^https?:\/\/([^/?#]+)/i);
    if (!match || match.length < 2) {
      return '';
    }
    const host: string = match[1].toLowerCase();
    if (host.length === 0 || host.indexOf('.') < 0) {
      return '';
    }
    return value;
  }

  /** 取根域名，例如 https://www.1cbh.cc/a -> 1cbh.cc */
  static rootDomain(url: string): string {
    const match: RegExpMatchArray | null = url.match(/^https?:\/\/([^/?#]+)/i);
    if (!match || match.length < 2) {
      return '';
    }
    const host: string = match[1].toLowerCase();
    return host.startsWith('www.') ? host.substring(4) : host;
  }
}
