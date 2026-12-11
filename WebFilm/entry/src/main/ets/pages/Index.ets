import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { display, promptAction, window } from '@kit.ArkUI';
import {
  AVPlayerPage,
  AVPlayerSettingsScreen,
  PlayerEpisode,
  PlayerGestureSettingsScreen,
  PlayerOverlaySettings,
  PlayerPreferences,
  PlayerType,
  HistoryEntry,
  PlaybackMethodDialog
} from '@caojun/player';
import { BottomNavBar, BottomNavItem } from '@caojun/widgets-bottom-nav';
import { applyTheme, DEFAULT_ACCENT } from '@caojun/widgets-theme';
import { NavItem, PageMeta, VideoLine } from '../model/Models';
import { SettingsStore } from '../data/SettingsStore';
import { BrowserController, BrowserCallbacks } from '../web/BrowserController';
import { MineScreen } from '../ui/MineScreen';
import { MineCallbacks, MineHost } from '../ui/MineHost';

const UA: string =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

const MINE_VALUE: string = '__mine__';
const SEARCH_VALUE: string = '__search__';

interface NavEntry {
  item: BottomNavItem;
  path: string;
}

/** 注入到网页的 JS 桥接对象（名字仍是 AndroidBridge，复用 Android 版脚本）。 */
class WebBridge {
  onNav: (json: string) => void = () => {
  };
  onLines: (json: string) => void = () => {
  };
  onPageMeta: (json: string) => void = () => {
  };
  onProgress: (positionMs: number, durationMs: number, episode: string) => void = () => {
  };
  onPlayClick: (href: string, url: string, name: string) => boolean = () => false;
}

@Entry
@Component
struct Index {
  private webController: webview.WebviewController = new webview.WebviewController();
  private controller: BrowserController | null = null;
  private bridge: WebBridge = new WebBridge();
  private startUrl: string = 'https://www.1cbh.cc';

  @State private navItems: NavItem[] = [];
  @State private history: HistoryEntry[] = [];
  @State private lines: VideoLine[] = [];
  @State private pageTitle: string = '';
  @State private route: string = 'web';
  @State private showSearch: boolean = true;
  @State private searchResult: boolean = false;
  @State private keyword: string = '';
  @State private revision: number = 0;
  /** 已选栏目路径（随控制器回调同步，避免直接读取控制器导致刷新滞后）。 */
  @State private navSelectedPaths: string[] = [];
  @State private overlayAlpha: number = 0.82;
  @State private accent: string = DEFAULT_ACCENT;
  @State private selectedTab: string = '';
  @State private progress: number = 0;
  @State private topInset: number = 28;
  @State private bottomInset: number = 0;
  @State private screenHeight: number = 800;

  @State private showTopSearch: boolean = false;
  @State private searchDialogKeyword: string = '';
  @State private showLines: boolean = false;

  @State private showPlayer: boolean = false;
  @State private playerEpisodes: PlayerEpisode[] = [];
  @State private playerIndex: number = 0;
  @State private playerTitle: string = '';
  @State private showAvSettings: boolean = false;
  @State private showGestureSettings: boolean = false;
  @State private showPlaybackSheet: boolean = false;
  private pendingEntry: HistoryEntry | null = null;

  aboutToAppear(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const prefs = new PlayerPreferences(context);
    const accentColor: string = prefs.getAccentColor();
    this.accent = accentColor;
    applyTheme(accentColor);
    PlayerOverlaySettings.update(new SettingsStore(context).getOverlayAlpha());
    this.updateInsets(context);
    try {
      this.screenHeight = px2vp(display.getDefaultDisplaySync().height);
    } catch (e) {
      this.screenHeight = 800;
    }

    this.bridge.onNav = (json: string) => this.handleNav(json);
    this.bridge.onLines = (json: string) => this.handleLines(json);
    this.bridge.onPageMeta = (json: string) => this.handleMeta(json);
    this.bridge.onProgress = (positionMs: number, durationMs: number, episode: string) => {
      this.controller?.handleProgress(positionMs, durationMs, episode);
    };
    this.bridge.onPlayClick = (href: string, url: string, name: string): boolean => {
      return this.controller ? this.controller.handlePlayClick(href, url, name) : false;
    };

    const callbacks: BrowserCallbacks = {
      onNavChanged: (items: NavItem[], selected: string[]) => {
        this.navItems = items;
        this.navSelectedPaths = selected;
        const tabs: NavItem[] = this.bottomTabs();
        if (tabs.length > 0 && this.selectedTab.length === 0) {
          this.selectedTab = tabs[0].path;
        }
        if (tabs.length > 0) {
          this.showSearch = false;
        }
        if (tabs.length === 0 && this.keyword.length === 0) {
          this.showSearch = true;
        }
      },
      onHistoryChanged: (entries: HistoryEntry[]) => {
        this.history = entries;
        this.revision++;
      },
      onLinesChanged: (lines: VideoLine[]) => {
        this.lines = lines;
      },
      onMetaChanged: (meta: PageMeta) => {
        this.pageTitle = meta.title;
      },
      onOpenPlayer: (episodes: PlayerEpisode[], index: number, title: string) => {
        this.openPlayer(episodes, index, title);
      },
      onToast: (message: string) => {
        promptAction.showToast({ message: message, duration: 2000 });
      },
      onDownloadChanged: () => {
        this.revision++;
      }
    };

    this.controller = new BrowserController(context, this.webController, callbacks);
    this.controller.registerPlayer();
    this.navItems = this.controller.orderedNavItems();
    this.navSelectedPaths = this.controller.navSelected.slice();
    this.history = this.controller.history;
    this.overlayAlpha = this.controller.overlayAlpha;
    this.selectedTab = this.bottomTabs().length > 0 ? (this.bottomTabs()[0]?.path ?? '') : '';
    this.showSearch = this.bottomTabs().length === 0;
    this.startUrl = this.initialUrl();
    MineHost.controller = this.controller;
    MineHost.callbacks = this.mineCallbacks();
  }

  private async updateInsets(context: common.UIAbilityContext): Promise<void> {
    try {
      const win: window.Window = await window.getLastWindow(context);
      const top: number = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height;
      const bottom: number = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height;
      this.topInset = px2vp(top) > 0 ? px2vp(top) : 28;
      this.bottomInset = px2vp(bottom);
    } catch (e) {
      this.topInset = 28;
      this.bottomInset = 0;
    }
  }

  private initialUrl(): string {
    if (this.controller && this.selectedTab.length > 0) {
      return this.controller.tabUrl(this.selectedTab);
    }
    return this.controller ? this.controller.homeUrl() : 'https://www.1cbh.cc';
  }

  private handleNav(json: string): void {
    this.controller?.handleNav(json);
    if (this.controller) {
      this.navItems = this.controller.orderedNavItems();
      this.navSelectedPaths = this.controller.navSelected.slice();
      const tabs: NavItem[] = this.bottomTabs();
      if (tabs.length > 0 && this.selectedTab.length === 0) {
        this.selectedTab = tabs[0].path;
      }
      if (tabs.length === 0 && this.keyword.length === 0) {
        this.showSearch = true;
      }
    }
  }

  private handleLines(json: string): void {
    this.controller?.handleLines(json);
  }

  private handleMeta(json: string): void {
    this.controller?.handleMeta(json);
  }

  private openPlayer(episodes: PlayerEpisode[], index: number, title: string): void {
    if (episodes.length === 0) {
      promptAction.showToast({ message: '没有可播放的地址', duration: 2000 });
      return;
    }
    this.playerEpisodes = episodes;
    this.playerIndex = index < 0 ? 0 : index;
    this.playerTitle = title;
    this.showPlayer = true;
    this.controller?.setNativePlayerActive(true);
    if (this.controller) {
      const current: PlayerEpisode = episodes[this.playerIndex];
      this.controller.ensureDownload(current.url, title, current.episodeName);
      this.controller.autoDownloadOnWifi(true);
    }
  }

  private bottomTabs(): NavItem[] {
    const result: NavItem[] = [];
    const limit: number = this.maxTabs();
    for (let i = 0; i < this.navItems.length; i++) {
      const item: NavItem = this.navItems[i];
      if (this.navSelectedPaths.indexOf(item.path) >= 0) {
        result.push(item);
        if (result.length >= limit) {
          break;
        }
      }
    }
    return result;
  }

  private maxTabs(): number {
    try {
      const width: number = px2vp(display.getDefaultDisplaySync().width);
      const count: number = Math.floor(width / 58) - 1;
      return count < 2 ? 2 : (count > 6 ? 6 : count);
    } catch (e) {
      return 4;
    }
  }

  private showSearchHome(): boolean {
    return this.route === 'web' && this.bottomTabs().length === 0 && this.showSearch;
  }

  private navEntries(): NavEntry[] {
    const result: NavEntry[] = [];
    const tabs: NavItem[] = this.bottomTabs();
    if (tabs.length === 0) {
      result.push({
        item: { key: SEARCH_VALUE, label: '搜索', icon: $r('app.media.ic_search') },
        path: SEARCH_VALUE
      });
    } else {
      for (let i = 0; i < tabs.length; i++) {
        const item: NavItem = tabs[i];
        result.push({
          item: { key: item.path, label: item.label, icon: this.iconOf(item.iconKey) },
          path: item.path
        });
      }
    }
    result.push({
      item: { key: MINE_VALUE, label: '我的', icon: $r('app.media.ic_person') },
      path: MINE_VALUE
    });
    return result;
  }

  private iconOf(key: string): Resource {
    if (key === 'home') {
      return $r('app.media.ic_home');
    }
    if (key === 'movie') {
      return $r('app.media.ic_movie');
    }
    if (key === 'tv') {
      return $r('app.media.ic_tv');
    }
    if (key === 'variety') {
      return $r('app.media.ic_variety');
    }
    if (key === 'anime' || key === 'star') {
      return $r('app.media.ic_anime');
    }
    if (key === 'short') {
      return $r('app.media.ic_short');
    }
    if (key === 'news') {
      return $r('app.media.ic_news');
    }
    return $r('app.media.ic_playlist');
  }

  private isAllowed(url: string): boolean {
    if (url.startsWith('about:') || url.startsWith('data:') || url.startsWith('blob:')) {
      return true;
    }
    if (!/^https?:\/\//i.test(url)) {
      return false;
    }
    const base: string = this.controller ? this.controller.settings.getBaseUrl() : '';
    const root: string = this.domainOf(base);
    const host: string = this.domainOf(url);
    return root.length === 0 || host === root || host.endsWith(`.${root}`);
  }

  private domainOf(url: string): string {
    const match: RegExpMatchArray | null = url.match(/^https?:\/\/([^/?#:]+)/i);
    if (!match || match.length < 2) {
      return '';
    }
    let host: string = match[1].toLowerCase();
    if (host.startsWith('www.')) {
      host = host.substring(4);
    }
    return host;
  }

  private topTitle(): string {
    if (this.route === 'mine') {
      return '我的';
    }
    if (this.showSearchHome()) {
      return '影视浏览器';
    }
    if (this.pageTitle.length > 0) {
      return this.pageTitle;
    }
    const tabs: NavItem[] = this.bottomTabs();
    const current: NavItem | undefined = tabs.find((item: NavItem) => item.path === this.selectedTab);
    return current ? current.label : '首页';
  }

  private chooseTab(path: string): void {
    if (path === MINE_VALUE) {
      this.route = 'mine';
      this.controller?.refreshHistory();
      return;
    }
    this.route = 'web';
    if (path === SEARCH_VALUE) {
      this.showSearch = !this.searchResult;
      return;
    }
    const c: BrowserController | null = this.controller;
    if (!c) {
      return;
    }
    this.showSearch = false;
    const target: string = c.tabUrl(path);
    const current: string = c.currentPageUrl();
    if (current.indexOf(target) === 0) {
      try {
        c.controller.runJavaScript('window.scrollTo(0,0)');
      } catch (e) {
      }
      return;
    }
    this.selectedTab = path;
    c.loadTab(path);
  }

  private openHistory(entry: HistoryEntry): void {
    // 用内置/外部播放器时保留「我的」页面，关闭播放器后仍回到历史
    const nativePlayer: boolean =
      (entry.lastPlayer === PlayerType.AVPLAYER || entry.lastPlayer === PlayerType.EXTERNAL) &&
        entry.videoUrl.length > 0;
    if (!nativePlayer) {
      this.route = 'web';
    }
    this.controller?.openHistory(entry);
  }

  private openPlaybackMenu(entry: HistoryEntry): void {
    this.pendingEntry = entry;
    this.showPlaybackSheet = true;
  }

  private choosePlayer(player: string): void {
    const entry: HistoryEntry | null = this.pendingEntry;
    if (!entry || !this.controller) {
      return;
    }
    if (player === PlayerType.WEB) {
      this.route = 'web';
      this.controller.openHistoryInWeb(entry);
    } else if (player === PlayerType.AVPLAYER) {
      this.controller.openHistoryPlayer(entry);
    } else {
      this.controller.openHistoryExternally(entry);
    }
  }

  private episodeUrl(entry: HistoryEntry, episodeKey: string): string {
    const progress = entry.episodes[episodeKey];
    return progress ? progress.videoUrl : '';
  }

  private doSearch(value: string): void {
    const text: string = value.trim();
    if (text.length === 0 || !this.controller) {
      return;
    }
    this.keyword = text;
    this.searchResult = true;
    this.showSearch = false;
    this.showTopSearch = false;
    this.route = 'web';
    this.controller.search(text);
  }

  private openLines(): void {
    if (this.lines.length === 0) {
      promptAction.showToast({ message: '还没解析到视频地址，请稍后再点', duration: 2000 });
      return;
    }
    this.showLines = true;
  }

  private handleBack(): boolean {
    if (this.showPlayer) {
      this.showPlayer = false;
      this.controller?.setNativePlayerActive(false);
      this.controller?.refreshHistory();
      return true;
    }
    if (this.showPlaybackSheet) {
      this.showPlaybackSheet = false;
      return true;
    }
    if (this.showGestureSettings) {
      this.showGestureSettings = false;
      this.showAvSettings = true;
      return true;
    }
    if (this.showAvSettings) {
      this.showAvSettings = false;
      return true;
    }
    if (this.showTopSearch) {
      this.showTopSearch = false;
      return true;
    }
    if (this.showLines) {
      this.showLines = false;
      return true;
    }
    if (this.route === 'mine') {
      this.route = 'web';
      return true;
    }
    const c: BrowserController | null = this.controller;
    if (!c) {
      return false;
    }
    if (this.bottomTabs().length === 0 && this.searchResult) {
      const url: string = c.currentPageUrl();
      if (url.indexOf('/search/') >= 0 || !c.goBack()) {
        this.searchResult = false;
        this.showSearch = true;
        return true;
      }
    }
    if (c.goBack()) {
      return true;
    }
    const tabs: NavItem[] = this.bottomTabs();
    if (tabs.length > 0 && this.selectedTab !== tabs[0].path) {
      this.chooseTab(tabs[0].path);
      return true;
    }
    return false;
  }

  onBackPress(): boolean {
    return this.handleBack();
  }

  @Builder
  topBar() {
    Column() {
      Row() {
        if (this.route !== 'mine' && !this.showSearchHome()) {
          Text('‹')
            .fontSize(26)
            .fontColor('#E8E8EE')
            .width(36)
            .height(40)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.handleBack();
            })
        }
        Text(this.topTitle())
          .fontSize(15)
          .fontColor('#E8E8EE')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: this.route === 'mine' ? 16 : 0 })

        if (this.route !== 'mine' && !this.showSearchHome()) {
          Text('搜索')
            .fontSize(13)
            .fontColor('#E8E8EE')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .onClick(() => {
              this.searchDialogKeyword = '';
              this.showTopSearch = true;
            })
          Text('刷新')
            .fontSize(13)
            .fontColor('#E8E8EE')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .onClick(() => {
              this.controller?.reload();
            })
          if (this.controller && this.controller.isPlayingPage) {
            Text('线路')
              .fontSize(13)
              .fontColor(this.accent)
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .onClick(() => this.openLines())
          }
        }
      }
      .width('100%')
      .padding({ left: 4, right: 12, top: this.topInset, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      if (this.progress > 0 && this.progress < 100) {
        Row()
          .width(`${this.progress}%`)
          .height(2)
          .backgroundColor(this.accent)
      }
    }
    .width('100%')
    .backgroundColor('#16161C')
  }

  @Builder
  searchHome() {
    Column() {
      Text('影视浏览器')
        .fontSize(22)
        .fontColor('#E8E8EE')
        .margin({ bottom: 8 })
      Text('输入片名或演员，搜索影视资源')
        .fontSize(13)
        .fontColor('#A9ADB8')
        .margin({ bottom: 24 })
      Row() {
        TextInput({ text: this.keyword, placeholder: '输入片名或演员' })
          .layoutWeight(1)
          .fontSize(14)
          .fontColor('#E8E8EE')
          .placeholderColor('#6F7480')
          .caretColor(this.accent)
          .height(44)
          .backgroundColor('#16161C')
          .borderRadius(22)
          .onChange((value: string) => this.keyword = value)
          .onSubmit(() => this.doSearch(this.keyword))
        Button('搜索')
          .height(44)
          .borderRadius(22)
          .fontSize(14)
          .backgroundColor(this.accent)
          .fontColor('#FFFFFF')
          .margin({ left: 8 })
          .onClick(() => this.doSearch(this.keyword))
      }
      .width('86%')

      Text('在「我的 → 栏目」勾选栏目后，底部会出现导航')
        .fontSize(11)
        .fontColor('#A9ADB8')
        .margin({ top: 16 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#0E0E12')
  }

  @Builder
  linesSheet() {
    Column() {
      Blank()
      Column() {
        Row() {
          Text('视频线路').fontSize(16).fontColor('#E8E8EE').layoutWeight(1)
          Text('关闭').fontSize(13).fontColor('#A9ADB8').onClick(() => this.showLines = false)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 6 })

        Text('选择一集，再选择用哪种方式播放。')
          .fontSize(11)
          .fontColor('#A9ADB8')
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })

        List({ space: 6 }) {
          ForEach(this.lines, (line: VideoLine) => {
            ListItem() {
              Row() {
                Column() {
                  Text(line.name + (line.current ? '  · 当前' : ''))
                    .fontSize(14)
                    .fontColor(line.current ? this.accent : '#E8E8EE')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(line.url.split('://').length > 1 ? line.url.split('://')[1].split('/')[0] : line.url)
                    .fontSize(11)
                    .fontColor('#A9ADB8')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('下载')
                  .fontSize(12)
                  .fontColor(this.accent)
                  .padding(8)
                  .onClick(() => {
                    this.controller?.ensureDownload(line.url, this.pageTitle, line.name);
                    promptAction.showToast({ message: '已加入下载', duration: 2000 });
                  })
              }
              .width('100%')
              .padding({ left: 12, right: 8, top: 8, bottom: 8 })
              .backgroundColor('#23232B')
              .borderRadius(8)
              .onClick(() => {
                this.showLines = false;
                this.controller?.openLine(line);
              })
            }
          }, (line: VideoLine) => line.url)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 16 })
      }
      .width('100%')
      .height('58%')
      .backgroundColor('#1A1A20')
      .borderRadius({ topLeft: 16, topRight: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('rgba(0,0,0,0.45)')
    .onClick(() => this.showLines = false)
  }

  @Builder
  topSearchDialog() {
    Column() {
      Column() {
        Text('搜索影片')
          .fontSize(16)
          .fontColor('#E8E8EE')
          .width('100%')
          .padding({ bottom: 12 })
        TextInput({ text: this.searchDialogKeyword, placeholder: '输入片名或演员' })
          .width('100%')
          .fontSize(14)
          .fontColor('#E8E8EE')
          .placeholderColor('#6F7480')
          .caretColor(this.accent)
          .height(44)
          .backgroundColor('#23232B')
          .borderRadius(8)
          .onChange((value: string) => this.searchDialogKeyword = value)
          .onSubmit(() => this.doSearch(this.searchDialogKeyword))
        Row({ space: 12 }) {
          Blank()
          Button('取消')
            .fontSize(13)
            .backgroundColor('#2A2A33')
            .fontColor('#E8E8EE')
            .onClick(() => this.showTopSearch = false)
          Button('搜索')
            .fontSize(13)
            .backgroundColor(this.accent)
            .fontColor('#FFFFFF')
            .onClick(() => this.doSearch(this.searchDialogKeyword))
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .width('86%')
      .padding(20)
      .backgroundColor('#1A1A20')
      .borderRadius(16)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('rgba(0,0,0,0.6)')
    .onClick(() => this.showTopSearch = false)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.topBar()

        Stack({ alignContent: Alignment.Bottom }) {
          Web({ src: this.startUrl, controller: this.webController })
            .width('100%')
            .height('100%')
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .fileAccess(true)
            .mixedMode(MixedMode.All)
            .userAgent(UA)
            .visibility(this.route === 'mine' || this.showSearchHome() ? Visibility.Hidden : Visibility.Visible)
            .javaScriptProxy({
              object: this.bridge,
              name: 'AndroidBridge',
              methodList: ['onNav', 'onLines', 'onPageMeta', 'onProgress', 'onPlayClick'],
              controller: this.webController
            })
            .onPageBegin((event) => {
              this.progress = 0;
              this.controller?.onPageBegin(event.url);
            })
            .onPageEnd((event) => {
              this.controller?.onPageEnd(event.url);
              const padding: number = Math.round(64 + this.bottomInset);
              try {
                this.webController.runJavaScript(
                  `(function(){if(document.body){document.body.style.paddingBottom='${padding}px';}})()`
                );
              } catch (e) {
              }
            })
            .onProgressChange((event) => {
              this.progress = event.newProgress;
            })
            .onTitleReceive((event) => {
              this.controller?.setPageTitle(event.title);
            })
            .onLoadIntercept((event) => {
              const url: string = event.data.getRequestUrl();
              return !this.isAllowed(url);
            })
            .onInterceptRequest((event) => {
              const url: string = event.request.getRequestUrl();
              if (this.controller && this.controller.isAdBlockEnabled() && url.indexOf('ads.min.css') >= 0) {
                const response = new WebResourceResponse();
                response.setResponseMimeType('text/css');
                response.setResponseEncoding('utf-8');
                response.setResponseData('');
                return response;
              }
              return null;
            })

          if (this.showSearchHome()) {
            this.searchHome()
          }

          if (this.route === 'mine' && this.controller) {
            Column() {
              MineScreen({
                entries: this.history,
                navItems: this.navItems,
                revision: this.revision,
                overlayAlpha: this.overlayAlpha,
                maxTabs: this.maxTabs(),
                bottomInset: this.bottomInset
              })
            }
            .width('100%')
            .height('100%')
            .backgroundColor('#0E0E12')
          }

          if (this.showLines) {
            this.linesSheet()
          }

          // 底部导航
          if (!this.showPlayer && !this.showAvSettings && !this.showGestureSettings) {
            Column() {
              Blank()
              Column() {
                BottomNavBar({
                  items: this.navEntries().map((entry: NavEntry) => entry.item),
                  selected: this.route === 'mine' ? MINE_VALUE :
                    (this.bottomTabs().length === 0 ? SEARCH_VALUE : this.selectedTab),
                  containerAlpha: this.overlayAlpha,
                  onSelected: (key: string) => this.chooseTab(key)
                })
              }
              .id('bottom-nav')
              .width('100%')
              .padding({ bottom: this.bottomInset })
              .backgroundColor(`rgba(22,22,28,${this.overlayAlpha})`)
            }
            .width('100%')
            .height('100%')
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')

      // 搜索对话框
      if (this.showTopSearch) {
        this.topSearchDialog()
      }

      // 播放方式菜单
      if (this.showPlaybackSheet && this.pendingEntry) {
        PlaybackMethodDialog({
          title: this.pendingEntry ? this.pendingEntry.title : '',
          onChoose: (player: string) => {
            this.showPlaybackSheet = false;
            this.choosePlayer(player);
          },
          onCopy: () => {
            if (this.pendingEntry) {
              this.controller?.copyHistoryUrl(this.pendingEntry);
            }
            this.showPlaybackSheet = false;
          },
          onClose: () => {
            this.showPlaybackSheet = false;
          }
        })
          .width('100%')
          .height('100%')
      }

      // 内置播放器
      if (this.showPlayer) {
        AVPlayerPage({
          episodes: this.playerEpisodes,
          startIndex: this.playerIndex,
          title: this.playerTitle,
          referer: this.controller ? this.controller.settings.getBaseUrl() : '',
          topInset: this.topInset,
          bottomInset: this.bottomInset,
          onClose: (historyKey: string, episodeKey: string, episodeName: string) => {
            this.showPlayer = false;
            this.controller?.setNativePlayerActive(false);
            if (historyKey.length > 0) {
              this.controller?.notePlayerEpisode(historyKey, episodeKey, episodeName);
            }
            this.controller?.refreshHistory();
            this.controller?.autoDownloadOnWifi(true);
          },
          onEpisodeChanged: (historyKey: string, episodeKey: string, episodeName: string) => {
            this.controller?.notePlayerEpisode(historyKey, episodeKey, episodeName);
          }
        })
          .width('100%')
          .height('100%')
      }

      // AVPlayer 设置
      if (this.showAvSettings) {
        AVPlayerSettingsScreen({
          onOpenGestures: () => {
            this.showAvSettings = false;
            this.showGestureSettings = true;
          }
        })
          .width('100%')
          .height('100%')
      }

      // 手势与播放
      if (this.showGestureSettings) {
        Column() {
          Row() {
            Text('‹ 返回')
              .fontSize(14)
              .fontColor(this.accent)
              .padding(12)
              .onClick(() => {
                this.showGestureSettings = false;
                this.showAvSettings = true;
              })
          }
          .width('100%')
          .backgroundColor('#16161C')

          PlayerGestureSettingsScreen()
            .layoutWeight(1)
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#16161C')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0E0E12')
  }

  private removeDownloadsOf(entry: HistoryEntry): void {
    if (!this.controller) {
      return;
    }
    const urls: string[] = [];
    if (entry.videoUrl.length > 0) {
      urls.push(entry.videoUrl);
    }
    const keys: string[] = Object.keys(entry.episodes);
    for (let i = 0; i < keys.length; i++) {
      const url: string = entry.episodes[keys[i]].videoUrl;
      if (url.length > 0) {
        urls.push(url);
      }
    }
    for (let i = 0; i < urls.length; i++) {
      this.controller.downloads.remove(urls[i]);
    }
    this.revision++;
  }

  private confirmRemoveHistory(entry: HistoryEntry): void {
    AlertDialog.show({
      title: '删除历史',
      message: `删除「${entry.title}」？`,
      autoCancel: true,
      buttons: [
        {
          value: '取消',
          action: () => {
          }
        },
        {
          value: '仅删记录',
          action: () => {
            this.controller?.removeHistory(entry.key);
          }
        },
        {
          value: '连下载一起删',
          fontColor: '#FF6B6B',
          action: () => {
            this.removeDownloadsOf(entry);
            this.controller?.removeHistory(entry.key);
          }
        }
      ]
    });
  }

  private confirmClearHistory(): void {
    if (this.history.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '清空历史',
      message: '清空所有观看记录？',
      autoCancel: true,
      buttons: [
        {
          value: '取消',
          action: () => {
          }
        },
        {
          value: '仅清记录',
          action: () => {
            this.controller?.clearHistory();
          }
        },
        {
          value: '清记录和缓存',
          fontColor: '#FF6B6B',
          action: () => {
            if (this.controller) {
              const tasks = this.controller.downloads.list();
              for (let i = 0; i < tasks.length; i++) {
                this.controller.downloads.remove(tasks[i].url);
              }
              this.controller.clearVideoCache();
            }
            this.controller?.clearHistory();
            this.revision++;
          }
        }
      ]
    });
  }

  private mineCallbacks(): MineCallbacks {
    return {
      onOpenHistory: (entry: HistoryEntry) => this.openHistory(entry),
      onLongPressHistory: (entry: HistoryEntry) => this.openPlaybackMenu(entry),
      onOpenEpisode: (entry: HistoryEntry, episodeKey: string) => {
        const progress = entry.episodes[episodeKey];
        const hasVideo: boolean = progress !== undefined && progress.videoUrl.length > 0;
        // 有视频地址时会打开 AVPlayer，保持「我的」页面
        if (!hasVideo) {
          this.route = 'web';
        }
        this.controller?.openEpisode(entry, episodeKey);
      },
      onDownloadEpisode: (entry: HistoryEntry, episodeKey: string) => {
        const url: string = this.episodeUrl(entry, episodeKey);
        if (url.length === 0) {
          promptAction.showToast({ message: '这一集还没有视频地址', duration: 2000 });
          return;
        }
        const progress = entry.episodes[episodeKey];
        this.controller?.downloads.enqueue(
          url,
          entry.title,
          progress ? progress.episodeName : '',
          this.controller ? this.controller.settings.getBaseUrl() : ''
        );
        this.revision++;
      },
      onPauseDownload: (entry: HistoryEntry, episodeKey: string) => {
        this.controller?.downloads.pause(this.episodeUrl(entry, episodeKey));
        this.revision++;
      },
      onResumeDownload: (entry: HistoryEntry, episodeKey: string) => {
        this.controller?.downloads.resume(
          this.episodeUrl(entry, episodeKey),
          this.controller ? this.controller.settings.getBaseUrl() : ''
        );
        this.revision++;
      },
      onRemoveDownload: (entry: HistoryEntry, episodeKey: string) => {
        this.controller?.downloads.remove(this.episodeUrl(entry, episodeKey));
        this.revision++;
      },
      onRemoveHistory: (entry: HistoryEntry) => {
        this.confirmRemoveHistory(entry);
      },
      onClearHistory: () => {
        this.confirmClearHistory();
      },
      onOpenPath: (path: string) => {
        this.route = 'web';
        this.chooseTab(path);
      },
      onOpenAvSettings: () => {
        this.showAvSettings = true;
      },
      onOpenGestureSettings: () => {
        this.showGestureSettings = true;
      },
      onChanged: () => {
        const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
        const prefs = new PlayerPreferences(context);
        this.accent = prefs.getAccentColor();
        applyTheme(this.accent);
        this.overlayAlpha = this.controller ? this.controller.overlayAlpha : this.overlayAlpha;
        PlayerOverlaySettings.update(this.overlayAlpha);
        this.revision++;
      }
    };
  }
}
