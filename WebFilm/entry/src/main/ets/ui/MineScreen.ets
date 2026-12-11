import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  DownloadState,
  HistoryEntry,
  HistoryPanel,
  PlayerPreferences,
  PlayerType,
  PlayerVideoCache
} from '@caojun/player';
import { SegmentedControl } from '@caojun/widgets-segmented-widgettheme';
import { SegmentedOption } from '@caojun/widgets-segmented-common';

import { TrafficPanel } from '@caojun/traffic';
import { NavItem } from '../model/Models';
import { SettingsStore } from '../data/SettingsStore';
import { BrowserController } from '../web/BrowserController';

import { MineCallbacks, MineHost } from './MineHost';

/** 「我的」页：历史 / 栏目 / 流量 / 设置。 */
@Component
export struct MineScreen {
  private controller: BrowserController = MineHost.controller as BrowserController;
  @Prop entries: HistoryEntry[] = [];
  @Prop @Watch('onNavItemsChanged') navItems: NavItem[] = [];
  @Prop revision: number = 0;
  @Prop overlayAlpha: number = 0.82;
  @Prop maxTabs: number = 5;
  @Prop bottomInset: number = 0;
  callbacks: MineCallbacks = MineHost.callbacks as MineCallbacks;
  @State private tab: string = 'history';
  @State private baseUrlInput: string = '';
  @State private navTouched: boolean = false;
  /** 栏目本地顺序，供拖动排序即时更新；父组件更新时通过 @Watch 同步。 */
  @State private navList: NavItem[] = [];
  /** 本地勾选快照：确保数量与复选框即时刷新。 */
  @State private selectedPaths: string[] = [];
  @State private accent: string = '#FF7A45';
  @State private adBlockOn: boolean = true;
  private prefs: PlayerPreferences | null = null;
  @StorageProp('widget.accent') themeAccent: string = '#FF7A45';
  @StorageProp('app.surface') surface: string = '#16161C';
  @StorageProp('app.surfaceVariant') surfaceVariant: string = '#23232B';
  @StorageProp('app.onBackground') onBackground: string = '#E8E8EE';
  @StorageProp('app.onSurfaceVariant') onSurfaceVariant: string = '#A9ADB8';

  private tabs: SegmentedOption[] = [
    { key: 'history', label: '历史' },
    { key: 'nav', label: '栏目' },
    { key: 'traffic', label: '流量' },
    { key: 'settings', label: '设置' }
  ];

  aboutToAppear(): void {
    this.prefs = new PlayerPreferences(getContext(this) as common.Context);
    this.baseUrlInput = this.controller.settings.getBaseUrl();
    this.accent = this.prefs.getAccentColor();
    this.navTouched = this.controller.navSelectionTouched();
    this.adBlockOn = this.controller.isAdBlockEnabled();
    this.navList = this.navItems.slice();
    this.selectedPaths = this.controller.navSelected.slice();
  }

  private onNavItemsChanged(): void {
    this.navList = this.navItems.slice();
    this.selectedPaths = this.controller.navSelected.slice();
  }

  /** 拖动过程中只改本地顺序，避免父组件刷新打断拖拽。 */
  private reorderNavLocal(from: number, to: number): void {
    if (from === to || from < 0 || to < 0 || from >= this.navList.length) {
      return;
    }
    const list: NavItem[] = this.navList.slice();
    const moved: NavItem[] = list.splice(from, 1);
    if (moved.length === 0) {
      return;
    }
    const target: number = to > list.length ? list.length : to;
    list.splice(target, 0, moved[0]);
    this.navList = list;
  }

  /** 手指松开后再写回控制器并持久化。 */
  private persistNavOrder(): void {
    this.navTouched = true;
    this.controller.applyNavOrder(this.navList.map((item: NavItem) => item.path));
    this.navList = this.controller.orderedNavItems();
  }

  private toast(message: string): void {
    promptAction.showToast({ message: message, duration: 2000 });
  }

  private isDownloaded(url: string): boolean {
    if (url.length === 0) {
      return false;
    }
    const context: common.Context = getContext(this) as common.Context;
    return PlayerVideoCache.isComplete(context, url);
  }

  build() {
    Column() {
      Row() {
        Text('我的')
          .fontSize(18)
          .fontColor(this.onBackground)
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 10 })

      SegmentedControl({
        options: this.tabs,
        selected: this.tab,
        onSelected: (key: string) => {
          this.tab = key;
        }
      })
        .margin({ left: 16, right: 16 })

      if (this.tab === 'history') {
        Column() {
          HistoryPanel({
            entries: this.entries,
            revision: this.revision,
            lookup: {
              progress: (url: string) => {
                const task = this.controller.downloads.taskOf(url);
                if (task) {
                  return this.controller.downloads.progressOf(url);
                }
                return this.isDownloaded(url) ? 1 : 0;
              },
              state: (url: string) => {
                const task = this.controller.downloads.taskOf(url);
                if (task) {
                  return task.state;
                }
                return this.isDownloaded(url) ? DownloadState.COMPLETED : '';
              },
              error: (url: string) => {
                const task = this.controller.downloads.taskOf(url);
                return task ? task.error : '';
              }
            },
            onOpen: (entry: HistoryEntry) => this.callbacks.onOpenHistory(entry),
            onLongPress: (entry: HistoryEntry) => this.callbacks.onLongPressHistory(entry),
            onOpenEpisode: (entry: HistoryEntry, key: string) => this.callbacks.onOpenEpisode(entry, key),
            onDownloadEpisode: (entry: HistoryEntry, key: string) => this.callbacks.onDownloadEpisode(entry, key),
            onPauseDownload: (entry: HistoryEntry, key: string) => this.callbacks.onPauseDownload(entry, key),
            onResumeDownload: (entry: HistoryEntry, key: string) => this.callbacks.onResumeDownload(entry, key),
            onRemoveDownload: (entry: HistoryEntry, key: string) => this.callbacks.onRemoveDownload(entry, key),
            onRemove: (entry: HistoryEntry) => this.callbacks.onRemoveHistory(entry),
            onClear: () => this.callbacks.onClearHistory()
          })
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 8 })
      }

      if (this.tab === 'nav') {
        this.navTab()
      }

      if (this.tab === 'traffic') {
        Column() {
          TrafficPanel()
        }
        .layoutWeight(1)
        .padding({ top: 8 })
      }

      if (this.tab === 'settings') {
        this.settingsTab()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: 76 + this.bottomInset })
    .backgroundColor('#0E0E12')
  }

  @Builder
  navTab() {
    Column() {
      Row() {
        Text('底部栏目').fontSize(14).fontColor(this.onBackground).layoutWeight(1)
        Text(`已选 ${this.selectedPaths.length} / 最多 ${this.maxTabs}`)
          .fontSize(11)
          .fontColor(this.onSurfaceVariant)
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 12, bottom: 6 })

      Text(this.controller.navSelectionTouched()
        ? '勾选控制显示；按住栏目行（或右侧手柄）不放，再上下拖动排序；点击栏目名直接打开。'
        : '默认不勾选；一个都不选时主界面显示搜索页。')
        .fontSize(11)
        .fontColor(this.onSurfaceVariant)
        .width('100%')
        .padding({ left: 4, right: 4, bottom: 6 })

      List({ space: 6 }) {
        ForEach(this.navList, (item: NavItem, index: number) => {
          ListItem() {
            Row() {
              // 自绘复选框：避免 Toggle 重建时触发 onChange，导致误取消其它栏目
              Text('✓')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.selectedPaths.indexOf(item.path) >= 0 ? '#FFFFFF' : Color.Transparent)
                .textAlign(TextAlign.Center)
                .width(22)
                .height(22)
                .borderRadius(11)
                .borderWidth(1.5)
                .borderColor(this.selectedPaths.indexOf(item.path) >= 0 ? this.themeAccent : this.onSurfaceVariant)
                .backgroundColor(this.selectedPaths.indexOf(item.path) >= 0 ? this.themeAccent : Color.Transparent)
                .margin({ right: 10 })
                .onClick(() => {
                  const checked: boolean = this.selectedPaths.indexOf(item.path) < 0;
                  this.controller.toggleNav(item.path, checked, this.maxTabs);
                  this.selectedPaths = this.controller.navSelected.slice();
                  this.navList = this.controller.orderedNavItems();
                  this.navTouched = true;
                })

              Column() {
                Text(item.label)
                  .fontSize(14)
                  .fontColor(this.onBackground)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                Text(item.path)
                  .fontSize(10)
                  .fontColor(this.onSurfaceVariant)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .onClick(() => this.callbacks.onOpenPath(item.path))

              // 拖动手柄：长按列表项即可拖动排序
              Column({ space: 3 }) {
                Row().width(16).height(2).borderRadius(1).backgroundColor(this.onSurfaceVariant)
                Row().width(16).height(2).borderRadius(1).backgroundColor(this.onSurfaceVariant)
                Row().width(16).height(2).borderRadius(1).backgroundColor(this.onSurfaceVariant)
              }
              .padding({ left: 10, right: 4, top: 12, bottom: 12 })
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .backgroundColor(this.surface)
            .borderRadius(10)
          }
        }, (item: NavItem) => item.path)
          .onMove((from: number, to: number) => {
            this.reorderNavLocal(from, to);
          }, {
            onDrop: (index: number) => {
              this.persistNavOrder();
            }
          })
      }
      .layoutWeight(1)
      .width('100%')

      Column() {
        Row() {
          Text('浮层透明度').fontSize(13).fontColor(this.onBackground).layoutWeight(1)
          Text(`${Math.round(this.overlayAlpha * 100)}%`).fontSize(12).fontColor(this.onSurfaceVariant)
        }
        .width('100%')
        Slider({ value: this.overlayAlpha * 100, min: 0, max: 100 })
          .selectedColor(this.themeAccent)
          .width('100%')
          .onChange((value: number, mode: SliderChangeMode) => {
            this.controller.updateOverlayAlpha(value / 100);
            this.overlayAlpha = value / 100;
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.controller.persistOverlayAlpha();
              this.callbacks.onChanged();
            }
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })
    }
    .layoutWeight(1)
    .padding({ left: 16, right: 16 })
  }

  @Builder
  settingsTab() {
    Scroll() {
      Column({ space: 10 }) {
        // 站点
        Text('站点').fontSize(13).fontColor(this.onSurfaceVariant).width('100%').margin({ top: 10 })
        Column() {
          Row() {
            Text('域名').fontSize(14).fontColor(this.onBackground).width(80)
            TextInput({ text: this.baseUrlInput, placeholder: 'https://www.1cbh.cc' })
              .layoutWeight(1)
              .fontSize(13)
              .fontColor('#E8E8EE')
              .placeholderColor('#6F7480')
              .caretColor(this.themeAccent)
              .backgroundColor('#23232B')
              .borderRadius(8)
              .onChange((value: string) => this.baseUrlInput = value)
            Button('保存')
              .fontSize(12)
              .height(32)
              .margin({ left: 8 })
              .onClick(() => {
                const normalized: string = SettingsStore.normalize(this.baseUrlInput);
                if (normalized.length === 0) {
                  this.toast('域名格式不正确');
                  return;
                }
                this.baseUrlInput = normalized;
                this.controller.changeBaseUrl(normalized);
                this.toast('域名已更新');
              })
          }
          .width('100%')
          .padding(10)

          Row() {
            Blank()
            Button('恢复默认域名')
              .fontSize(12)
              .height(30)
              .backgroundColor('#2A2A33')
              .fontColor('#E8E8EE')
              .onClick(() => {
                this.baseUrlInput = SettingsStore.DEFAULT_BASE_URL;
                this.controller.changeBaseUrl(SettingsStore.DEFAULT_BASE_URL);
                this.toast('已恢复默认域名');
              })
          }
          .width('100%')
          .padding({ left: 10, right: 10, bottom: 10 })
        }
        .backgroundColor(this.surface)
        .borderRadius(10)

        // 播放
        Text('播放').fontSize(13).fontColor(this.onSurfaceVariant).width('100%')
        Column() {
          Text('默认播放器').fontSize(13).fontColor(this.onBackground).width('100%').padding({ bottom: 6 })
          SegmentedControl({
            options: [
              { key: PlayerType.WEB, label: 'App 内' },
              { key: PlayerType.AVPLAYER, label: 'AVPlayer' },
              { key: PlayerType.EXTERNAL, label: '外部播放器' }
            ],
            selected: this.prefs ? this.prefs.getDefaultPlayer() : PlayerType.AVPLAYER,
            onSelected: (key: string) => {
              if (this.prefs) {
                this.prefs.setDefaultPlayer(key);
              }
              this.revision++;
            },
            onLongSelected: (key: string) => {
              if (key === PlayerType.AVPLAYER) {
                this.callbacks.onOpenAvSettings();
              }
            }
          })
          Text('长按 AVPlayer 打开控制栏设置').fontSize(11).fontColor(this.onSurfaceVariant)
            .width('100%')
            .margin({ top: 6 })

          Row() {
            Text('WiFi 自动下载当前集和下一集').fontSize(13).fontColor(this.onBackground).layoutWeight(1)
            Toggle({
              type: ToggleType.Switch,
              isOn: this.prefs ? this.prefs.getAutoDownloadOnWifi() : true
            })
              .selectedColor(this.themeAccent)
              .onChange((isOn: boolean) => {
                if (this.prefs) {
                  this.prefs.setAutoDownloadOnWifi(isOn);
                }
              })
          }
          .width('100%')
          .padding({ top: 12, bottom: 4 })

          Row() {
            Text('允许移动网络下载').fontSize(13).fontColor(this.onBackground).layoutWeight(1)
            Toggle({
              type: ToggleType.Switch,
              isOn: this.prefs ? this.prefs.getDownloadOnMobileData() : false
            })
              .selectedColor(this.themeAccent)
              .onChange((isOn: boolean) => {
                if (this.prefs) {
                  this.prefs.setDownloadOnMobileData(isOn);
                }
              })
          }
          .width('100%')
          .padding({ top: 8, bottom: 4 })

          Row() {
            Text('手势与播放').fontSize(13).fontColor(this.themeAccent).layoutWeight(1)
            Text('›').fontSize(16).fontColor(this.onSurfaceVariant)
          }
          .width('100%')
          .padding({ top: 12, bottom: 4 })
          .onClick(() => this.callbacks.onOpenGestureSettings())
        }
        .backgroundColor(this.surface)
        .borderRadius(10)
        .padding(12)

        // 广告拦截
        Text('广告拦截').fontSize(13).fontColor(this.onSurfaceVariant).width('100%')
        Row() {
          Column() {
            Text('隐藏广告位与广告样式').fontSize(13).fontColor(this.onBackground).width('100%')
            Text('不影响播放器；切换后会重新加载当前页').fontSize(11).fontColor(this.onSurfaceVariant)
              .width('100%')
              .margin({ top: 2 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.adBlockOn })
            .selectedColor(this.themeAccent)
            .onChange((isOn: boolean) => {
              this.adBlockOn = isOn;
              this.controller.setAdBlockEnabled(isOn);
              this.toast(isOn ? '已开启广告拦截' : '已关闭广告拦截');
            })
        }
        .width('100%')
        .padding(12)
        .backgroundColor(this.surface)
        .borderRadius(10)

        // 主题色
        Text('主题颜色').fontSize(13).fontColor(this.onSurfaceVariant).width('100%')
        Column() {
          Row({ space: 10 }) {
            ForEach(this.accentChoices(), (color: string) => {
              Row()
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(color)
                .borderWidth(this.accent === color ? 2 : 0)
                .borderColor('#FFFFFF')
                .onClick(() => {
                  this.accent = color;
                  if (this.prefs) {
                    this.prefs.setAccentColor(color);
                  }
                  this.callbacks.onChanged();
                })
            }, (color: string) => color)
          }
          .width('100%')
        }
        .backgroundColor(this.surface)
        .borderRadius(10)
        .padding(12)

        // 缓存
        Text('缓存').fontSize(13).fontColor(this.onSurfaceVariant).width('100%')
        Column({ space: 8 }) {
          Row() {
            Text('网页缓存').fontSize(13).fontColor(this.onBackground).layoutWeight(1)
            Text(this.formatBytes(this.controller.webCacheSize())).fontSize(12).fontColor(this.onSurfaceVariant)
            Button('清除').fontSize(12).height(28).margin({ left: 8 }).onClick(() => {
              AlertDialog.show({
                title: '清除网页缓存',
                message: '删除页面和图片缓存？删除后需要重新下载。',
                autoCancel: true,
                primaryButton: {
                  value: '取消',
                  action: () => {
                  }
                },
                secondaryButton: {
                  value: '清除',
                  fontColor: this.themeAccent,
                  action: () => {
                    this.controller.clearWebCache();
                    this.revision++;
                  }
                }
              });
            })
          }
          .width('100%')
          Row() {
            Text('视频缓存').fontSize(13).fontColor(this.onBackground).layoutWeight(1)
            Text(this.formatBytes(this.controller.videoCacheSize())).fontSize(12).fontColor(this.onSurfaceVariant)
            Button('清除').fontSize(12).height(28).margin({ left: 8 }).onClick(() => {
              AlertDialog.show({
                title: '清除视频缓存',
                message: '删除所有视频缓存和下载任务？',
                autoCancel: true,
                primaryButton: {
                  value: '取消',
                  action: () => {
                  }
                },
                secondaryButton: {
                  value: '清除',
                  fontColor: this.themeAccent,
                  action: () => {
                    this.controller.clearVideoCache();
                    this.revision++;
                  }
                }
              });
            })
          }
          .width('100%')
        }
        .backgroundColor(this.surface)
        .borderRadius(10)
        .padding(12)

        Text('关于').fontSize(13).fontColor(this.onSurfaceVariant).width('100%').margin({ top: 6 })
        Column() {
          Text('影视浏览器 1.0').fontSize(13).fontColor(this.onBackground).width('100%')
          Text('只做网页封装，不修改影片资源。视频缓存仅保存在本机，可在上方手动清除。')
            .fontSize(11)
            .fontColor(this.onSurfaceVariant)
            .width('100%')
            .margin({ top: 4 })
          Text('视频内容由站点提供，版权归其合法持有人所有；仅建议自用。')
            .fontSize(11)
            .fontColor(this.onSurfaceVariant)
            .width('100%')
            .margin({ top: 4, bottom: 20 })
        }
        .backgroundColor(this.surface)
        .borderRadius(10)
        .padding(12)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .layoutWeight(1)
    .width('100%')
  }

  private accentChoices(): string[] {
    return ['#FF7A45', '#FF5252', '#FFB300', '#4CAF50', '#26C6DA', '#5C6BC0', '#AB47BC', '#EC407A'];
  }

  private formatBytes(bytes: number): string {
    if (bytes <= 0) {
      return '0 B';
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(0)} KB`;
    }
    if (bytes < 1024 * 1024 * 1024) {
      return `${(bytes / 1024 / 1024).toFixed(1)} MB`;
    }
    return `${(bytes / 1024 / 1024 / 1024).toFixed(2)} GB`;
  }
}
