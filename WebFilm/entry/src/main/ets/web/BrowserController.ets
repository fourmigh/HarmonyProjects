import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { connection } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';

import { NavItem, PageMeta, SitePick, VideoLine } from '../model/Models';
import { SettingsStore } from '../data/SettingsStore';
import { PageInjector } from './PageInjector';
import { SiteMovieSearcher } from './SiteMovieSearcher';
import { PlayPageResolver } from './PlayPageResolver';
// TMDb API Key 来自环境变量 TMDB_API_KEY：
// https://www.themoviedb.org/settings/api 中的「API 密钥（API Key）」（v3 auth）。
// 不要使用「API 读访问令牌（API Read Access Token）」。
// 由 hvigorfile.ts 在构建时生成 config/TmdbKey.ets，该文件不要提交。
import { TMDB_API_KEY } from '../config/TmdbKey';

import {
  EpisodeProgress,
  EpisodeSeed,
  HistoryEntry,
  HistoryStore,
  PlayerDownloads,
  PlayerEpisode,
  PlayerLauncher,
  PlayerOverlaySettings,
  PlayerPreferences,
  PlayerProgressBus,
  PlayerProgressListener,
  PlayerRepairBus,
  PlayerType,
  PlayerVideoCache
} from '@caojun/player';
import { Series, SeriesResolver } from '@caojun/series';

const NAV_TIMEOUT_MS: number = 6000;
const SERIES_PREFIX: string = 's:';

/** 页面回调：控制器不直接持有 UI，状态变化通过回调推送。 */
export interface BrowserCallbacks {
  onNavChanged: (items: NavItem[], selected: string[]) => void;
  onHistoryChanged: (entries: HistoryEntry[]) => void;
  onLinesChanged: (lines: VideoLine[]) => void;
  onMetaChanged: (meta: PageMeta) => void;
  onOpenPlayer: (episodes: PlayerEpisode[], index: number, title: string) => void;
  onToast: (message: string) => void;
  onDownloadChanged: () => void;
}

/** 网页壳控制器，对应 Android 的 BrowserController。 */
export class BrowserController {
  settings: SettingsStore;
  playerPreferences: PlayerPreferences;
  historyStore: HistoryStore;
  downloads: PlayerDownloads;
  controller: webview.WebviewController;

  private callbacks: BrowserCallbacks;
  private context: common.UIAbilityContext;
  private seriesResolver: SeriesResolver;

  navItems: NavItem[] = [];
  navOrder: string[] = [];
  navSelected: string[] = [];
  navReady: boolean = false;
  overlayAlpha: number = 0.82;

  pageTitle: string = '';
  currentUrl: string = '';
  lines: VideoLine[] = [];
  history: HistoryEntry[] = [];
  isPlayingPage: boolean = false;
  private pendingSeekMs: number = 0;
  private pendingClearHistory: boolean = false;
  private nativePlayerActive: boolean = false;

  setNativePlayerActive(active: boolean): void {
    this.nativePlayerActive = active;
  }

  /** 播放器切集/关闭时，把当前集写回历史并刷新列表。 */
  notePlayerEpisode(historyKey: string, episodeKey: string, episodeName: string): void {
    this.historyStore.setCurrentEpisode(historyKey, episodeKey, episodeName);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
  }
  private lastRecordedUrl: string = '';

  constructor(context: common.UIAbilityContext, controller: webview.WebviewController, callbacks: BrowserCallbacks) {
    this.context = context;
    this.controller = controller;
    this.callbacks = callbacks;
    this.settings = new SettingsStore(context);
    this.playerPreferences = new PlayerPreferences(context);
    this.historyStore = new HistoryStore(context);
    this.downloads = PlayerDownloads.get(context);
    this.seriesResolver = new SeriesResolver(context, TMDB_API_KEY);
    this.overlayAlpha = this.settings.getOverlayAlpha();
    this.navOrder = this.settings.getNavOrder();
    this.navSelected = this.settings.getNavSelected();
    this.navItems = this.loadNav();
    this.history = this.historyStore.load();
    this.downloads.setListener(() => this.callbacks.onDownloadChanged());
  }

  /** 注册播放进度与源修复回调。 */
  registerPlayer(): void {
    const listener: PlayerProgressListener = {
      onProgress: (historyKey: string, episodeKey: string, positionMs: number, durationMs: number) => {
        this.historyStore.updateProgress(historyKey, episodeKey, positionMs, durationMs, '');
        this.history = this.historyStore.load();
        this.callbacks.onHistoryChanged(this.history);
      },
      onEpisodeChanged: (historyKey: string, episodeKey: string, episodeName: string) => {
        this.historyStore.setCurrentEpisode(historyKey, episodeKey, episodeName);
        this.history = this.historyStore.load();
        this.callbacks.onHistoryChanged(this.history);
        this.autoDownloadOnWifi(false);
      },
      onCompleted: (historyKey: string, episodeKey: string) => {
        this.autoDownloadOnWifi(true);
      }
    };
    PlayerRepairBus.register({
      repair: (historyKey: string, episodeKey: string, title: string) => {
        this.repairEpisode(historyKey, episodeKey, title);
      }
    });
    PlayerProgressBus.register(listener);
  }

  // ------------------------------------------------------------------ 地址与栏目

  homeUrl(): string {
    return `${this.settings.getBaseUrl()}/index.html`;
  }

  tabUrl(path: string): string {
    const base: string = this.settings.getBaseUrl();
    return path === '/index.html' || path === '/' ? this.homeUrl() : `${base}${path}`;
  }

  loadTab(path: string): void {
    // 切换栏目后把该页作为返回栈起点
    this.pendingClearHistory = true;
    this.loadUrl(this.tabUrl(path));
  }

  loadUrl(url: string): void {
    try {
      this.controller.loadUrl(url);
    } catch (e) {
      this.callbacks.onToast('页面打开失败');
    }
  }

  reload(): void {
    if (this.currentUrl.length > 0) {
      this.loadUrl(this.currentUrl);
    }
  }

  search(keyword: string): void {
    const base: string = this.settings.getBaseUrl();
    this.loadUrl(`${base}/search/index.html?keyword=${encodeURIComponent(keyword)}`);
  }

  goBack(): boolean {
    try {
      if (this.controller.accessBackward()) {
        this.controller.backward();
        return true;
      }
    } catch (e) {
      return false;
    }
    return false;
  }

  currentPageUrl(): string {
    return this.currentUrl;
  }

  /** 网页标题变化时更新顶栏标题（对应 Android 的 onReceivedTitle）。 */
  setPageTitle(raw: string): void {
    const title: string = this.cleanTitle(raw);
    if (title.length > 0) {
      this.pageTitle = title;
    }
  }

  isAdBlockEnabled(): boolean {
    return this.settings.getAdBlockEnabled();
  }

  setAdBlockEnabled(value: boolean): void {
    this.settings.setAdBlockEnabled(value);
    this.reload();
  }

  /** 线路面板里选中一条线路，用 AVPlayer 播放当前集。 */
  openLine(line: VideoLine): void {
    if (this.currentUrl.indexOf('/p/') < 0) {
      this.callbacks.onToast('请在播放页使用');
      return;
    }
    if (!/^https?:\/\//i.test(line.url)) {
      this.callbacks.onToast('线路地址无效');
      return;
    }
    const target = this.historyTarget(this.currentUrl);
    const displayName: string = this.displayEpisodeName(target.key, target.episodeKey, line.name);
    this.rememberPlayChoice(target.key, line.url, PlayerType.AVPLAYER, this.currentUrl, target.episodeKey, displayName);
    if (this.lines.length > 0) {
      this.seedEpisodes(target.key, this.currentUrl, this.lines);
    }
    const episodes: PlayerEpisode[] = this.playlistFor(target.key, target.episodeKey);
    if (episodes.length === 0) {
      this.callbacks.onToast('没有可播放的地址');
      return;
    }
    const index: number = episodes.findIndex((item: PlayerEpisode) => item.episodeKey === target.episodeKey);
    const entryTitle: string = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === target.key)?.title ?? this.pageTitle;
    this.historyStore.setLastPlayer(target.key, PlayerType.AVPLAYER);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
    this.callbacks.onOpenPlayer(episodes, index < 0 ? 0 : index, entryTitle);
    this.runJs(PageInjector.pauseAllScript());
  }

  changeBaseUrl(baseUrl: string): void {
    this.settings.setBaseUrl(baseUrl);
    this.settings.clearNav();
    this.navItems = this.fallbackNav();
    this.navOrder = [];
    this.navSelected = [];
    this.navReady = false;
    this.settings.setNavSelectionTouched(false);
    this.callbacks.onNavChanged(this.orderedNavItems(), this.navSelected);
    this.loadTab('/index.html');
  }

  // ------------------------------------------------------------------ 网页事件

  /** 页面开始加载：尽早注入样式，减少闪烁。 */
  onPageBegin(url: string): void {
    this.currentUrl = url;
    if (this.settings.getAdBlockEnabled()) {
      this.runJs(PageInjector.INJECT_CSS_JS);
    }
  }

  /** 页面加载完成：精简页面、挂播放钩子、提取导航与线路。 */
  onPageEnd(url: string): void {
    this.currentUrl = url;
    this.isPlayingPage = url.indexOf('/p/') >= 0;
    if (this.settings.getAdBlockEnabled()) {
      this.runJs(PageInjector.INJECT_JS);
    }
    this.runJs(PageInjector.HOOK_PLAY_JS);
    this.runJs(PageInjector.EXTRACT_NAV_JS);
    this.runJs(PageInjector.TRACK_PROGRESS_JS);
    if (this.isPlayingPage) {
      this.runJs(PageInjector.EXTRACT_META_JS);
      this.runJs(PageInjector.EXTRACT_LINES_JS);
      if (this.playerPreferences.getDefaultPlayer() !== PlayerType.WEB) {
        this.runJs(PageInjector.DISABLE_WEB_PLAYER_JS);
      }
      if (this.pendingSeekMs > 0) {
        this.runJs(PageInjector.seekScript(this.pendingSeekMs));
        this.pendingSeekMs = 0;
      }
    }
    if (this.pendingClearHistory) {
      this.pendingClearHistory = false;
      try {
        this.controller.clearHistory();
      } catch (e) {
        // 忽略清历史失败
      }
    }
  }

  private runJs(script: string): void {
    try {
      this.controller.runJavaScript(script);
    } catch (e) {
      // 页面切换过程中注入失败可忽略
    }
  }

  /** 网页里的 window.AndroidBridge.onNav */
  handleNav(json: string): void {
    const items: NavItem[] = this.parseNav(json);
    if (items.length < 3) {
      return;
    }
    this.navReady = true;
    const cacheItems: NavCacheItem[] = [];
    for (let i = 0; i < items.length; i++) {
      cacheItems.push({ name: items[i].label, path: items[i].path });
    }
    this.settings.saveNav(this.settings.getBaseUrl(), JSON.stringify(cacheItems));
    this.navItems = items;
    this.normalizeNavConfig();
    this.callbacks.onNavChanged(this.orderedNavItems(), this.navSelected);
  }

  /** 网页里的 window.AndroidBridge.onLines */
  handleLines(json: string): void {
    this.lines = this.parseLines(json);
    this.callbacks.onLinesChanged(this.lines);
    if (this.currentUrl.indexOf('/p/') >= 0 && this.lines.length > 0) {
      this.seedEpisodes(this.historyTarget(this.currentUrl).key, this.currentUrl, this.lines);
    }
  }

  /** 网页里的 window.AndroidBridge.onPageMeta */
  handleMeta(json: string): void {
    let meta: PageMeta = { title: '', cover: '', episode: '' };
    try {
      meta = JSON.parse(json) as PageMeta;
    } catch (e) {
      return;
    }
    this.pageTitle = this.cleanTitle(meta.title);
    this.callbacks.onMetaChanged(meta);
    this.recordHistory(this.currentUrl, meta.title, meta.episode ?? '');
  }

  /** 网页里的 window.AndroidBridge.onProgress */
  handleProgress(positionMs: number, durationMs: number, episode: string): void {
    if (this.nativePlayerActive) {
      // 内置播放器打开期间，忽略网页播放器回传的进度，避免把当前集改回旧值
      return;
    }
    if (this.currentUrl.indexOf('/p/') < 0) {
      return;
    }
    const target = this.historyTarget(this.currentUrl);
    this.historyStore.updateProgress(target.key, target.episodeKey, positionMs, durationMs, episode);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
  }

  /**
   * 网页里的 window.AndroidBridge.onPlayClick
   * 返回 true 表示宿主接管，网页不再自己播放。
   */
  handlePlayClick(href: string, lineUrl: string, lineName: string): boolean {
    if (this.playerPreferences.getDefaultPlayer() === PlayerType.WEB) {
      return false;
    }
    const pageUrl: string = this.absoluteUrl(href) ?? href;
    if (pageUrl.indexOf('/p/') < 0) {
      return false;
    }
    if (lineUrl.length === 0 || !/^https?:\/\//i.test(lineUrl)) {
      return false;
    }
    const target = this.historyTarget(pageUrl);
    const saved: EpisodeProgress | null = this.historyStore.progressOf(target.key, target.episodeKey);
    const displayName: string = this.displayEpisodeName(target.key, target.episodeKey, lineName);
    this.rememberPlayChoice(target.key, lineUrl, PlayerType.AVPLAYER, pageUrl, target.episodeKey, displayName);
    if (this.lines.length > 0) {
      this.seedEpisodes(target.key, pageUrl, this.lines);
    }
    const episodes: PlayerEpisode[] = this.playlistFor(target.key, target.episodeKey);
    if (episodes.length === 0) {
      return false;
    }
    const index: number = episodes.findIndex(
      (item: PlayerEpisode) => item.episodeKey === target.episodeKey
    );
    this.callbacks.onOpenPlayer(episodes, index < 0 ? 0 : index, this.historyStore.load()
      .find((item: HistoryEntry) => item.key === target.key)?.title ?? this.pageTitle);
    if (this.playerPreferences.getDefaultPlayer() !== PlayerType.WEB) {
      this.runJs(PageInjector.pauseAllScript());
    }
    return true;
  }

  // ------------------------------------------------------------------ 历史

  openHistory(entry: HistoryEntry): void {
    const latest: HistoryEntry = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === entry.key) ?? entry;
    this.autoDownloadOnWifi(true);
    if (latest.lastPlayer === PlayerType.AVPLAYER && latest.videoUrl.length > 0) {
      this.openHistoryPlayer(latest);
    } else if (latest.lastPlayer === PlayerType.EXTERNAL && latest.videoUrl.length > 0) {
      PlayerLauncher.openExternal(this.context, latest.videoUrl);
    } else {
      this.historyStore.setLastPlayer(latest.key, PlayerType.WEB);
      this.history = this.historyStore.load();
      this.loadUrl(latest.url);
    }
  }

  openEpisode(entry: HistoryEntry, episodeKey: string): void {
    const latest: HistoryEntry = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === entry.key) ?? entry;
    const progress: EpisodeProgress | undefined = latest.episodes[episodeKey];
    if (!progress) {
      return;
    }
    if (progress.sourceInvalid) {
      this.repairEpisode(latest.key, episodeKey, latest.title);
      return;
    }
    this.historyStore.updatePage(latest.key, progress.url, episodeKey, progress.episodeName);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
    this.autoDownloadOnWifi(true);
    if (progress.videoUrl.length > 0) {
      this.historyStore.setLastPlayer(latest.key, PlayerType.AVPLAYER);
      this.historyStore.fillVideoUrl(latest.key, progress.videoUrl, episodeKey, true);
      const episodes: PlayerEpisode[] = this.playlistFor(latest.key, episodeKey);
      const index: number = episodes.findIndex((item: PlayerEpisode) => item.episodeKey === episodeKey);
      this.downloads.enqueue(progress.videoUrl, latest.title, progress.episodeName, this.settings.getBaseUrl());
      this.callbacks.onOpenPlayer(episodes, index < 0 ? 0 : index, latest.title);
    } else if (progress.url.length > 0) {
      this.historyStore.setLastPlayer(latest.key, PlayerType.WEB);
      this.history = this.historyStore.load();
      this.loadUrl(progress.url);
    }
  }

  openHistoryPlayer(entry: HistoryEntry): void {
    if (entry.videoUrl.length === 0) {
      this.callbacks.onToast('这条记录还没有视频地址，请先用 App 内播放一次');
      return;
    }
    const episodes: PlayerEpisode[] = this.playlistFor(entry.key, entry.episodeKey);
    const index: number = episodes.findIndex((item: PlayerEpisode) => item.episodeKey === entry.episodeKey);
    this.historyStore.setLastPlayer(entry.key, PlayerType.AVPLAYER);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
    this.downloads.enqueue(entry.videoUrl, entry.title, entry.episodeName, this.settings.getBaseUrl());
    this.callbacks.onOpenPlayer(episodes, index < 0 ? 0 : index, entry.title);
  }

  openHistoryInWeb(entry: HistoryEntry): void {
    this.historyStore.setLastPlayer(entry.key, PlayerType.WEB);
    this.history = this.historyStore.load();
    this.loadUrl(entry.url);
  }

  openHistoryExternally(entry: HistoryEntry): void {
    if (entry.videoUrl.length === 0) {
      this.callbacks.onToast('这条记录还没有视频地址，请先用 App 内播放一次');
      return;
    }
    this.historyStore.setLastPlayer(entry.key, PlayerType.EXTERNAL);
    this.history = this.historyStore.load();
    this.autoDownloadOnWifi(true);
    PlayerLauncher.openExternal(this.context, entry.videoUrl);
  }

  copyHistoryUrl(entry: HistoryEntry): void {
    const url: string = entry.videoUrl.length > 0 ? entry.videoUrl : '';
    if (url.length === 0) {
      this.callbacks.onToast('这条记录还没有视频地址');
      return;
    }
    PlayerLauncher.copyLink(this.context, url);
    this.callbacks.onToast('视频链接已复制');
  }

  removeHistory(key: string): void {
    this.historyStore.remove(key);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
  }

  clearHistory(): void {
    this.historyStore.clear();
    this.history = [];
    this.callbacks.onHistoryChanged(this.history);
  }

  refreshHistory(): void {
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
  }

  // ------------------------------------------------------------------ 播放列表

  playlistFor(historyKey: string, currentEpisodeKey: string): PlayerEpisode[] {
    const entry: HistoryEntry | undefined = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === historyKey);
    if (!entry) {
      return [];
    }
    const keys: string[] = this.episodeOrder(entry);
    const result: PlayerEpisode[] = [];
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      const progress: EpisodeProgress | undefined = entry.episodes[key];
      if (!progress || progress.videoUrl.length === 0) {
        continue;
      }
      const startMs: number = progress.durationMs > 0 &&
        progress.positionMs > progress.durationMs - 30000 ? 0 : progress.positionMs;
      result.push({
        historyKey: historyKey,
        episodeKey: key,
        episodeName: progress.episodeName.length > 0 ? progress.episodeName : `第 ${key} 集`,
        url: progress.videoUrl,
        pageUrl: progress.url.length > 0 ? progress.url : entry.url,
        positionMs: startMs
      });
    }
    return result;
  }

  private episodeOrder(entry: HistoryEntry): string[] {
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
      return this.episodeOrderKey(a, pa) - this.episodeOrderKey(b, pb);
    });
    return keys;
  }

  private episodeOrderKey(key: string, progress: EpisodeProgress): number {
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

  // ------------------------------------------------------------------ 记录与识别

  private recordHistory(url: string, rawTitle: string, episode: string): void {
    if (url.indexOf('/p/') < 0) {
      return;
    }
    if (this.lastRecordedUrl === url && this.lastRecordedUrl.length > 0) {
      return;
    }
    const title: string = this.cleanTitle(rawTitle.length > 0 ? rawTitle : this.pageTitle);
    if (title.length === 0) {
      return;
    }
    const target = this.historyTarget(url);
    const existing: HistoryEntry | undefined = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === target.key);
    if (existing) {
      const saved: EpisodeProgress | undefined = existing.episodes[target.episodeKey];
      this.historyStore.updatePage(target.key, url, target.episodeKey, episode);
      if (saved && saved.videoUrl.length > 0) {
        this.historyStore.fillVideoUrl(target.key, saved.videoUrl, target.episodeKey);
      }
      this.history = this.historyStore.load();
      this.callbacks.onHistoryChanged(this.history);
      if (target.episodeKey === '0' && existing.seriesId === 0) {
        this.identifySeries(target.key, title);
      }
      this.lastRecordedUrl = url;
      return;
    }
    const noEpisodes: Record<string, EpisodeProgress> = {};
    const created: HistoryEntry = {
      key: target.key,
      title: title,
      url: url,
      updatedAt: Date.now(),
      episodeName: episode,
      positionMs: 0,
      durationMs: 0,
      episodeKey: target.episodeKey,
      episodes: noEpisodes,
      videoUrl: this.currentVideoUrl(),
      lastPlayer: 'web',
      seriesId: 0,
      seriesName: '',
      seriesOrder: 0
    };
    this.historyStore.record(created);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
    this.lastRecordedUrl = url;
    if (this.lines.length > 0) {
      this.seedEpisodes(target.key, url, this.lines);
    }
    if (target.episodeKey === '0') {
      this.identifySeries(target.key, title);
    }
  }

  /** 电影（默认选集）后台识别是否属于某个系列，并整合成一条历史。 */
  private async identifySeries(key: string, title: string): Promise<void> {
    if (key.startsWith(SERIES_PREFIX)) {
      return;
    }
    let series: Series | null = null;
    try {
      series = await this.seriesResolver.resolve(title);
    } catch (e) {
      return;
    }
    if (!series || series.movies.length < 2) {
      return;
    }
    const base: string = this.settings.getBaseUrl();
    const titles: string[] = [];
    for (let i = 0; i < series.movies.length; i++) {
      const movie = series.movies[i];
      titles.push(movie.title);
      if (movie.originalTitle.length > 0 && movie.originalTitle !== movie.title) {
        titles.push(movie.originalTitle);
      }
    }
    const picks: SitePick[] = [];
    for (let i = 0; i < series.movies.length; i++) {
      const movie = series.movies[i];
      const query: string[] = [movie.title];
      if (movie.originalTitle.length > 0) {
        query.push(movie.originalTitle);
      }
      const pick: SitePick | null = await SiteMovieSearcher.pick(base, query);
      if (pick) {
        picks.push(pick);
      }
    }
    if (picks.length < 2) {
      return;
    }
    // 按上映年份排序
    picks.sort((a: SitePick, b: SitePick) => {
      const ya: string = this.yearOf(series as Series, a.candidate.title);
      const yb: string = this.yearOf(series as Series, b.candidate.title);
      return ya < yb ? -1 : (ya > yb ? 1 : 0);
    });
    const newKey: string = `${SERIES_PREFIX}${series.tmdbId}`;
    const titleValue: string = series.name.length > 0 ? series.name : title;
    let order: number = 0;
    for (let i = 0; i < picks.length; i++) {
      const pick: SitePick = picks[i];
      this.historyStore.upsertSeriesEntry(newKey, titleValue, pick.candidate.pageUrl, series.tmdbId, titleValue, []);
      this.historyStore.replaceEpisodeSource(
        newKey,
        pick.candidate.videoId,
        pick.candidate.pageUrl,
        pick.videoUrl,
        pick.candidate.title,
        pick.candidate.qualityRank,
        order
      );
      order++;
    }
    // 合并旧记录：把原电影的播放页删掉，统一到系列条目
    const old: HistoryEntry | undefined = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === key);
    if (old) {
      this.historyStore.remove(key);
    }
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
    this.callbacks.onToast(`已整合系列：${titleValue}`);
  }

  private yearOf(series: Series, movieTitle: string): string {
    for (let i = 0; i < series.movies.length; i++) {
      const movie = series.movies[i];
      if (movie.title === movieTitle || movie.originalTitle === movieTitle) {
        return movie.year;
      }
    }
    return '9999';
  }

  /** 源失效时重新搜索并替换。 */
  private async repairEpisode(historyKey: string, episodeKey: string, title: string): Promise<void> {
    const entry: HistoryEntry | undefined = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === historyKey);
    if (!entry) {
      return;
    }
    const progress: EpisodeProgress | undefined = entry.episodes[episodeKey];
    if (!progress) {
      return;
    }
    const pick: SitePick | null = await SiteMovieSearcher.pick(this.settings.getBaseUrl(), [title]);
    if (!pick || !pick.playable) {
      this.callbacks.onToast('没有可用线路');
      return;
    }
    this.historyStore.replaceEpisodeSource(
      historyKey,
      episodeKey,
      pick.candidate.pageUrl,
      pick.videoUrl,
      progress.episodeName,
      pick.candidate.qualityRank,
      progress.order
    );
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
    this.callbacks.onToast('已更换可用线路');
  }

  private seedEpisodes(key: string, pageUrl: string, lines: VideoLine[]): void {
    const match: RegExpMatchArray | null = pageUrl.match(/\/p\/\d+\/(\d+)/);
    const sid: string = match && match.length > 1 ? match[1] : '';
    const seeds: EpisodeSeed[] = [];
    for (let i = 0; i < lines.length; i++) {
      const line: VideoLine = lines[i];
      if (line.id.length === 0 || line.url.length === 0) {
        continue;
      }
      seeds.push({ id: line.id, name: line.name, videoUrl: line.url });
    }
    if (seeds.length === 0) {
      return;
    }
    this.historyStore.seedEpisodes(key, this.pageTitle, pageUrl, sid, seeds);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
  }

  private rememberPlayChoice(
    key: string,
    videoUrl: string,
    player: string,
    pageUrl: string,
    episodeKey: string,
    episodeName: string
  ): void {
    const existing: HistoryEntry | undefined = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === key);
    if (!existing) {
      const noEpisodes: Record<string, EpisodeProgress> = {};
      const entry: HistoryEntry = {
        key: key,
        title: this.pageTitle.length > 0 ? this.pageTitle : episodeName,
        url: pageUrl,
        updatedAt: Date.now(),
        episodeName: episodeName,
        positionMs: 0,
        durationMs: 0,
        episodeKey: episodeKey,
        episodes: noEpisodes,
        videoUrl: videoUrl,
        lastPlayer: player,
        seriesId: 0,
        seriesName: '',
        seriesOrder: 0
      };
      this.historyStore.record(entry);
    }
    this.historyStore.updatePage(key, pageUrl, episodeKey, episodeName);
    this.historyStore.setLastPlayer(key, player);
    this.historyStore.setVideoUrl(key, videoUrl, episodeKey);
    this.history = this.historyStore.load();
    this.callbacks.onHistoryChanged(this.history);
  }

  private displayEpisodeName(key: string, episodeKey: string, lineName: string): string {
    const entry: HistoryEntry | undefined = this.historyStore.load()
      .find((item: HistoryEntry) => item.key === key);
    const stored: string = entry?.episodes[episodeKey]?.episodeName ?? '';
    if (key.startsWith(SERIES_PREFIX)) {
      return stored.length > 0 ? stored : lineName;
    }
    return lineName.length > 0 ? lineName : stored;
  }

  // ------------------------------------------------------------------ 下载

  autoDownloadOnWifi(force: boolean): void {
    if (!this.playerPreferences.getAutoDownloadOnWifi()) {
      return;
    }
    // 仅在「纯移动网络」且未允许移动数据时跳过；WiFi / 有线网络都允许
    if (!force && this.isCellularOnly() && !this.playerPreferences.getDownloadOnMobileData()) {
      return;
    }
    const entries: HistoryEntry[] = this.historyStore.load();
    for (let i = 0; i < entries.length; i++) {
      this.downloadEntryNeighbors(entries[i]);
    }
  }

  private downloadEntryNeighbors(entry: HistoryEntry): void {
    const keys: string[] = this.episodeOrder(entry);
    if (keys.length === 0) {
      return;
    }
    const currentIndex: number = keys.indexOf(entry.episodeKey);
    const indexes: number[] = currentIndex >= 0 ? [currentIndex, currentIndex + 1] : [0];
    for (let i = 0; i < indexes.length; i++) {
      const index: number = indexes[i];
      if (index < 0 || index >= keys.length) {
        continue;
      }
      const progress: EpisodeProgress | undefined = entry.episodes[keys[index]];
      if (progress && progress.videoUrl.length > 0) {
        this.downloads.enqueue(progress.videoUrl, entry.title, progress.episodeName, this.settings.getBaseUrl());
      }
    }
  }

  ensureDownload(url: string, title: string, episode: string): void {
    if (url.length === 0) {
      return;
    }
    if (this.isCellularOnly() && !this.playerPreferences.getDownloadOnMobileData()) {
      return;
    }
    this.downloads.enqueue(url, title, episode, this.settings.getBaseUrl());
    this.downloads.focus(url, this.settings.getBaseUrl());
  }

  isCellularOnly(): boolean {
    return this.isMobileConnected() && !this.isWifiConnected();
  }

  isWifiConnected(): boolean {
    try {
      const handle: connection.NetHandle = connection.getDefaultNetSync();
      if (!handle) {
        return false;
      }
      const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(handle);
      return caps.bearerTypes.indexOf(connection.NetBearType.BEARER_WIFI) >= 0;
    } catch (e) {
      return false;
    }
  }

  isMobileConnected(): boolean {
    try {
      const handle: connection.NetHandle = connection.getDefaultNetSync();
      if (!handle) {
        return false;
      }
      const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(handle);
      return caps.bearerTypes.indexOf(connection.NetBearType.BEARER_CELLULAR) >= 0;
    } catch (e) {
      return false;
    }
  }

  // ------------------------------------------------------------------ 缓存

  webCacheSize(): number {
    try {
      return PlayerVideoCache.sizeOf(`${this.context.cacheDir}/webview`);
    } catch (e) {
      return 0;
    }
  }

  clearWebCache(): void {
    try {
      const dir: string = `${this.context.cacheDir}/webview`;
      if (fileIo.accessSync(dir)) {
        fileIo.rmdirSync(dir);
      }
      this.callbacks.onToast('网页缓存已清除');
    } catch (e) {
      this.callbacks.onToast('网页缓存清理失败');
    }
  }

  videoCacheSize(): number {
    return PlayerVideoCache.size(this.context);
  }

  clearVideoCache(): void {
    PlayerVideoCache.clear(this.context);
    this.callbacks.onToast('视频缓存已清除');
    this.callbacks.onDownloadChanged();
  }

  // ------------------------------------------------------------------ 栏目配置

  orderedNavItems(): NavItem[] {
    const byPath: Map<string, NavItem> = new Map<string, NavItem>();
    this.navItems.forEach((item: NavItem) => byPath.set(item.path, item));
    const result: NavItem[] = [];
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < this.navOrder.length; i++) {
      const path: string = this.navOrder[i];
      const item: NavItem | undefined = byPath.get(path);
      if (item && !seen.has(path)) {
        result.push(item);
        seen.add(path);
      }
    }
    for (let i = 0; i < this.navItems.length; i++) {
      const item: NavItem = this.navItems[i];
      if (!seen.has(item.path)) {
        result.push(item);
        seen.add(item.path);
      }
    }
    return result;
  }

  bottomNavItems(maxTabs: number): NavItem[] {
    return this.orderedNavItems()
      .filter((item: NavItem) => this.navSelected.indexOf(item.path) >= 0)
      .slice(0, maxTabs);
  }

  updateOverlayAlpha(value: number): void {
    const alpha: number = value < 0 ? 0 : (value > 1 ? 1 : value);
    this.overlayAlpha = alpha;
    PlayerOverlaySettings.update(alpha);
  }

  persistOverlayAlpha(): void {
    this.settings.setOverlayAlpha(this.overlayAlpha);
  }

  toggleNav(path: string, checked: boolean, maxTabs: number): void {
    if (checked) {
      if (this.navSelected.length >= maxTabs) {
        this.callbacks.onToast(`当前屏幕最多显示 ${maxTabs} 个栏目`);
        return;
      }
      if (this.navSelected.indexOf(path) < 0) {
        this.navSelected = this.navSelected.concat([path]);
      }
    } else {
      this.navSelected = this.navSelected.filter((item: string) => item !== path);
    }
    this.settings.setNavSelectionTouched(true);
    this.settings.saveNavConfig(this.navOrder, this.navSelected);
    this.callbacks.onNavChanged(this.orderedNavItems(), this.navSelected);
  }

  applyNavOrder(paths: string[]): void {
    if (paths.join('\n') === this.navOrder.join('\n')) {
      return;
    }
    this.navOrder = paths;
    this.settings.setNavSelectionTouched(true);
    this.settings.saveNavConfig(this.navOrder, this.navSelected);
    this.callbacks.onNavChanged(this.orderedNavItems(), this.navSelected);
  }

  navSelectionTouched(): boolean {
    return this.settings.getNavSelectionTouched();
  }

  setPendingSeek(positionMs: number): void {
    this.pendingSeekMs = positionMs;
  }

  // ------------------------------------------------------------------ 工具

  private loadNav(): NavItem[] {
    const cached: string = this.settings.getNavCacheJson();
    if (this.settings.getNavCacheBase() === this.settings.getBaseUrl() && cached.length > 0) {
      const items: NavItem[] = this.parseNav(cached);
      if (items.length >= 3) {
        return items;
      }
    }
    return this.fallbackNav();
  }

  /** 读取失败时的兜底：只保留「首页」，不展示可能过期的写死栏目。 */
  private fallbackNav(): NavItem[] {
    return [{ label: '首页', path: '/index.html', iconKey: 'home' }];
  }

  private parseNav(json: string): NavItem[] {
    let raw: NavParseItem[] = [];
    try {
      raw = JSON.parse(json) as NavParseItem[];
    } catch (e) {
      return [];
    }
    if (!Array.isArray(raw)) {
      return [];
    }
    const seen: Set<string> = new Set<string>();
    const result: NavItem[] = [];
    for (let i = 0; i < raw.length; i++) {
      const item: NavParseItem = raw[i];
      let label: string = (item.name ?? '').trim();
      let path: string = (item.path ?? '').trim();
      if (label.length > 12) {
        label = label.substring(0, 12);
      }
      if (path.length > 300) {
        path = path.substring(0, 300);
      }
      if (label.length === 0 || path.length === 0) {
        continue;
      }
      if (!path.startsWith('/')) {
        path = `/${path}`;
      }
      if (seen.has(path)) {
        continue;
      }
      seen.add(path);
      result.push({ label: label, path: path, iconKey: this.iconKeyFor(label) });
      if (result.length >= 12) {
        break;
      }
    }
    return result;
  }

  private normalizeNavConfig(): void {
    const paths: string[] = this.navItems.map((item: NavItem) => item.path);
    const pathSet: Set<string> = new Set<string>();
    for (let i = 0; i < paths.length; i++) {
      pathSet.add(paths[i]);
    }
    const seen: Set<string> = new Set<string>();
    const order: string[] = [];
    for (let i = 0; i < this.navOrder.length; i++) {
      const path: string = this.navOrder[i];
      if (pathSet.has(path) && !seen.has(path)) {
        order.push(path);
        seen.add(path);
      }
    }
    for (let i = 0; i < paths.length; i++) {
      if (!seen.has(paths[i])) {
        order.push(paths[i]);
        seen.add(paths[i]);
      }
    }
    this.navOrder = order;
    this.navSelected = this.navSelected.filter((path: string) => pathSet.has(path));
    this.settings.saveNavConfig(this.navOrder, this.navSelected);
  }

  private iconKeyFor(label: string): string {
    if (label.indexOf('首页') >= 0 || label.indexOf('主页') >= 0) {
      return 'home';
    }
    if (label.indexOf('电影') >= 0) {
      return 'movie';
    }
    if (label.indexOf('电视剧') >= 0 || label.indexOf('剧集') >= 0 || label.indexOf('连续剧') >= 0) {
      return 'tv';
    }
    if (label.indexOf('综艺') >= 0) {
      return 'variety';
    }
    if (label.indexOf('动漫') >= 0 || label.indexOf('动画') >= 0) {
      return 'anime';
    }
    if (label.indexOf('短剧') >= 0) {
      return 'short';
    }
    if (label.indexOf('资讯') >= 0 || label.indexOf('新闻') >= 0) {
      return 'news';
    }
    if (label.indexOf('专题') >= 0) {
      return 'star';
    }
    return 'default';
  }

  private parseLines(json: string): VideoLine[] {
    let raw: LineParseItem[] = [];
    try {
      raw = JSON.parse(json) as LineParseItem[];
    } catch (e) {
      return [];
    }
    if (!Array.isArray(raw)) {
      return [];
    }
    const result: Map<string, VideoLine> = new Map<string, VideoLine>();
    for (let i = 0; i < raw.length; i++) {
      const item: LineParseItem = raw[i];
      const url: string = item.url ?? '';
      if (!url.startsWith('http')) {
        continue;
      }
      const line: VideoLine = {
        name: (item.name ?? '').length > 0 ? (item.name as string) : `第 ${i + 1} 集`,
        url: url,
        id: item.id ?? '',
        current: item.current ?? false
      };
      if (!result.has(url)) {
        result.set(url, line);
      }
    }
    const values: VideoLine[] = [];
    result.forEach((value: VideoLine) => values.push(value));
    return values;
  }

  private currentVideoUrl(): string {
    for (let i = 0; i < this.lines.length; i++) {
      if (this.lines[i].current) {
        return this.lines[i].url;
      }
    }
    return this.lines.length > 0 ? this.lines[0].url : '';
  }

  /** 播放页地址 -> (历史 key, 集 key)。系列电影一条历史，key 是每部电影的 videoId。 */
  private historyTarget(url: string): HistoryTarget {
    const videoMatch: RegExpMatchArray | null = url.match(/\/p\/(\d+)/);
    if (!videoMatch || videoMatch.length < 2) {
      return { key: url, episodeKey: '0' };
    }
    const videoId: string = videoMatch[1];
    const path: string = url.replace(/^https?:\/\/[^/]+/i, '').split('?')[0];
    const parts: string[] = path.replace(/^\/+|\/+$/g, '').split('/');
    const urlEpisodeKey: string = parts.length > 3 && parts[3].length > 0 ? parts[3] : '0';
    const entries: HistoryEntry[] = this.historyStore.load();
    for (let i = 0; i < entries.length; i++) {
      const entry: HistoryEntry = entries[i];
      if (entry.key.startsWith(SERIES_PREFIX) &&
        entry.seriesId > 0 &&
        entry.episodes[videoId] !== undefined) {
        return { key: entry.key, episodeKey: videoId };
      }
    }
    return { key: `p:${videoId}`, episodeKey: urlEpisodeKey };
  }

  private absoluteUrl(href: string): string | null {
    if (href.length === 0) {
      return null;
    }
    if (/^https?:\/\//i.test(href)) {
      return href;
    }
    const base: string = this.settings.getBaseUrl();
    if (href.startsWith('/')) {
      return `${base}${href}`;
    }
    return `${base}/${href}`;
  }

  private cleanTitle(raw: string): string {
    let title: string = raw.trim();
    if (title.length === 0) {
      return '';
    }
    const match: RegExpMatchArray | null = title.match(/正在播放《(.+?)》/);
    if (match && match.length > 1) {
      return match[1].trim().substring(0, 80);
    }
    const separators: string[] = [' - 茶杯狐', '-茶杯狐', '_茶杯狐', '-免费高清', '免费高清在线'];
    for (let i = 0; i < separators.length; i++) {
      const index: number = title.indexOf(separators[i]);
      if (index >= 0) {
        title = title.substring(0, index);
      }
    }
    return title.trim().substring(0, 80);
  }
}

interface NavParseItem {
  name?: string;
  path?: string;
}

interface NavCacheItem {
  name: string;
  path: string;
}

interface LineParseItem {
  id?: string;
  name?: string;
  url?: string;
  current?: boolean;
}

interface HistoryTarget {
  key: string;
  episodeKey: string;
}
