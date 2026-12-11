import { media } from '@kit.MediaKit';
import { display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PlayerEpisode } from './Models';
import { PlayerPreferences } from './PlayerPreferences';
import { PlayerProgressBus } from './PlayerProgressBus';
import { PlayerOverlaySettings } from './PlayerOverlaySettings';
import { PlayerTheme } from './PlayerTheme';
import { PlayerVideoCache } from './PlayerVideoCache';
import { PlayerDownloads, DownloadState } from './PlayerDownloads';
import { LocalMediaServer } from './LocalMediaServer';

const UA: string =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

function formatTime(ms: number): string {
  if (!isFinite(ms) || ms <= 0) {
    return '00:00';
  }
  const total: number = Math.floor(ms / 1000);
  const h: number = Math.floor(total / 3600);
  const m: number = Math.floor((total % 3600) / 60);
  const s: number = total % 60;
  const mm: string = m < 10 ? `0${m}` : `${m}`;
  const ss: string = s < 10 ? `0${s}` : `${s}`;
  return h > 0 ? `${h}:${mm}:${ss}` : `${mm}:${ss}`;
}

/** 接收 XComponent 的 surface 创建回调，拿到 surfaceId 后再创建 AVPlayer。 */
class PlayerSurfaceController extends XComponentController {
  onSurfaceReady: (surfaceId: string) => void = () => {
  };
  onSurfaceSize: (width: number, height: number) => void = () => {
  };

  onSurfaceCreated(surfaceId: string): void {
    this.onSurfaceReady(surfaceId);
  }

  onSurfaceChanged(surfaceId: string, rect: SurfaceRect): void {
    this.onSurfaceSize(rect.surfaceWidth, rect.surfaceHeight);
  }
}

/**
 * 鸿蒙内置播放器页（对应 Android 的 Media3PlayerActivity）。
 * AVPlayer + XComponent，控制栏和手势全部用 ArkUI 自己实现。
 */
@Component
export struct AVPlayerPage {
  episodes: PlayerEpisode[] = [];
  @Prop startIndex: number = 0;
  title: string = '';
  referer: string = '';
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  onClose: (historyKey: string, episodeKey: string, episodeName: string) => void = () => {
  };
  onEpisodeChanged: (historyKey: string, episodeKey: string, episodeName: string) => void = () => {
  };

  @State index: number = 0;
  @State playing: boolean = false;
  @State prepared: boolean = false;
  @State buffering: boolean = true;
  @State currentMs: number = 0;
  @State duration: number = 0;
  @State showControls: boolean = true;
  @State fullscreen: boolean = false;
  @State message: string = '';
  @State speedLabel: string = '1.0x';
  @State showEpisodes: boolean = false;
  @State waitingDownload: boolean = false;
  @StorageProp('player.overlayAlpha') overlayAlpha: number = PlayerOverlaySettings.DEFAULT_ALPHA;

  private player: media.AVPlayer | null = null;
  private surfaceId: string = '';
  private surfaceController: PlayerSurfaceController = new PlayerSurfaceController();
  private prefs: PlayerPreferences | null = null;
  private hideTimer: number = -1;
  private lastReport: number = 0;
  private speed: number = 1.0;
  private gestureStartX: number = 0;
  private gestureStartPosition: number = 0;
  private gestureStartVolume: number = 1.0;
  private gestureStartBrightness: number = 0.5;
  private gestureSeeking: boolean = false;
  private volume: number = 1.0;
  private screenWidth: number = 360;
  private screenHeight: number = 800;
  private windowBrightness: number = 0.5;
  private mainWindow: window.Window | null = null;
  @State private hintText: string = '';
  private hintTimer: number = -1;
  private waitingSurface: boolean = false;

  aboutToAppear(): void {
    this.prefs = new PlayerPreferences(getContext(this) as common.Context);
    PlayerTheme.accent = this.prefs.getAccentColor();
    this.index = this.startIndex < 0 ? 0 : this.startIndex;
    this.surfaceController.onSurfaceReady = (surfaceId: string) => {
      this.surfaceId = surfaceId;
      hilog.info(0x0000, 'AVPLAYERDBG', 'surface ready %{public}s', surfaceId);
      if (this.player) {
        if (this.waitingSurface) {
          this.waitingSurface = false;
          this.player.surfaceId = surfaceId;
          this.player.prepare();
        } else {
          const state: string = this.player.state;
          if (state !== 'idle' && state !== 'released' && state !== 'error') {
            this.player.surfaceId = surfaceId;
          }
        }
      }
    };
    this.createPlayer();
    this.scheduleHide();
    try {
      const size = display.getDefaultDisplaySync();
      this.screenWidth = px2vp(size.width);
      this.screenHeight = px2vp(size.height);
    } catch (e) {
      this.screenWidth = 360;
      this.screenHeight = 800;
    }
    this.loadWindowBrightness();
  }

  aboutToDisappear(): void {
    this.release();
  }

  private currentEpisode(): PlayerEpisode | null {
    return this.index >= 0 && this.index < this.episodes.length ? this.episodes[this.index] : null;
  }

  private async createPlayer(): Promise<void> {
    this.release();
    this.buffering = true;
    this.prepared = false;
    this.message = '';
    this.waitingSurface = false;
    try {
      const player: media.AVPlayer = await media.createAVPlayer();
      this.player = player;
      hilog.info(0x0000, 'AVPLAYERDBG', 'player created %{public}d', this.surfaceId.length);
      player.on('stateChange', (state: string) => {
        hilog.info(0x0000, 'AVPLAYERDBG', 'state %{public}s', state);
        if (state === 'initialized') {
          // surfaceId 只能在 initialized 状态首次绑定
          if (this.surfaceId.length > 0) {
            player.surfaceId = this.surfaceId;
            this.waitingSurface = false;
            player.prepare();
          } else {
            this.waitingSurface = true;
          }
        } else if (state === 'prepared') {
          this.prepared = true;
          this.buffering = false;
          this.duration = player.duration;
          this.applyScaleType();
          const episode: PlayerEpisode | null = this.currentEpisode();
          if (episode) {
            // 初始化/切集完成后同步一次当前集，确保历史标记与实际播放一致
            PlayerProgressBus.episodeChanged(episode.historyKey, episode.episodeKey, episode.episodeName);
          }
          if (episode && episode.positionMs > 3000) {
            player.seek(episode.positionMs, media.SeekMode.SEEK_CLOSEST);
          }
          player.play();
          this.playing = true;
        } else if (state === 'playing') {
          this.playing = true;
          this.buffering = false;
        } else if (state === 'paused') {
          this.playing = false;
        } else if (state === 'completed') {
          this.playing = false;
          this.reportProgress(true);
        } else if (state === 'stopped' || state === 'released') {
          this.playing = false;
        }
      });
      player.on('timeUpdate', (time: number) => {
        this.currentMs = time;
        if (this.duration <= 0) {
          this.duration = player.duration;
        }
        this.reportProgress(false);
      });
      player.on('bufferingUpdate', (infoType: media.BufferingInfoType, value: number) => {
        if (infoType === media.BufferingInfoType.BUFFERING_START) {
          this.buffering = true;
        } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
          this.buffering = false;
        }
      });
      player.on('error', (error: BusinessError) => {
        hilog.error(0x0000, 'AVPLAYERDBG', 'error %{public}d %{public}s', error.code, error.message);
        this.buffering = false;
        this.message = `播放失败：${error.message}`;
      });
      const source: string = await this.playUrl();
      if (source.length === 0) {
        this.buffering = false;
        this.message = '没有播放地址';
        return;
      }
      try {
        player.url = source;
      } catch (e) {
        this.buffering = false;
        this.message = '设置播放地址失败';
      }
    } catch (e) {
      hilog.error(0x0000, 'AVPLAYERDBG', 'createAVPlayer failed');
      this.message = '播放器初始化失败';
    }
  }

  private async playUrl(): Promise<string> {
    const episode: PlayerEpisode | null = this.currentEpisode();
    if (!episode) {
      return '';
    }
    const context: common.Context = getContext(this) as common.Context;
    const task = PlayerDownloads.get(context).taskOf(episode.url);
    let playlistName: string = '';
    if (task !== null) {
      if (task.state === DownloadState.FAILED || task.state === DownloadState.PAUSED) {
        return episode.url;
      }
      playlistName = task.state === DownloadState.COMPLETED ? 'index.m3u8' : 'full.m3u8';
    } else if (PlayerVideoCache.isComplete(context, episode.url)) {
      playlistName = 'index.m3u8';
    } else {
      return episode.url;
    }
    try {
      const base: string = await LocalMediaServer.get(context).baseUrl();
      return `${base}/${PlayerVideoCache.keyOf(episode.url)}/${playlistName}`;
    } catch (e) {
      return episode.url;
    }
  }

  private headers(): Record<string, string> {
    const header: Record<string, string> = {
      'User-Agent': UA
    };
    if (this.referer.length > 0) {
      header['Referer'] = this.referer;
    }
    return header;
  }

  private openEpisode(index: number, keepControls: boolean): void {
    if (index < 0 || index >= this.episodes.length) {
      return;
    }
    const previous: PlayerEpisode | null = this.currentEpisode();
    if (this.player && previous) {
      this.reportProgress(false);
    }
    this.index = index;
    this.currentMs = 0;
    this.duration = 0;
    const episode: PlayerEpisode = this.episodes[index];
    PlayerProgressBus.episodeChanged(episode.historyKey, episode.episodeKey, episode.episodeName);
    this.onEpisodeChanged(episode.historyKey, episode.episodeKey, episode.episodeName);
    this.createPlayer();    if (keepControls) {
      this.showControls = true;
      this.scheduleHide();
    }
  }

  private reportProgress(completed: boolean): void {
    const episode: PlayerEpisode | null = this.currentEpisode();
    if (!episode) {
      return;
    }
    const now: number = Date.now();
    if (!completed && now - this.lastReport < 5000) {
      return;
    }
    this.lastReport = now;
    PlayerProgressBus.progress(episode.historyKey, episode.episodeKey, this.currentMs, this.duration);
    if (completed) {
      PlayerProgressBus.completed(episode.historyKey, episode.episodeKey);
    }
  }

  private release(): void {
    const player: media.AVPlayer | null = this.player;
    this.player = null;
    if (player) {
      try {
        player.off('stateChange');
        player.off('timeUpdate');
        player.off('bufferingUpdate');
        player.off('error');
        player.release();
      } catch (e) {
        // 忽略释放失败
      }
    }
  }

  private togglePlay(): void {
    const player: media.AVPlayer | null = this.player;
    if (!player || !this.prepared) {
      return;
    }
    if (this.playing) {
      player.pause();
    } else {
      player.play();
    }
    this.showControls = true;
    this.scheduleHide();
  }

  private seekTo(ms: number): void {
    const player: media.AVPlayer | null = this.player;
    if (!player || !this.prepared) {
      return;
    }
    const target: number = ms < 0 ? 0 : (ms > this.duration ? this.duration : ms);
    try {
      player.seek(target, media.SeekMode.SEEK_CLOSEST);
    } catch (e) {
      // 忽略 seek 失败
    }
    this.currentMs = target;
  }

  private cycleSpeed(): void {
    const values: number[] = [1.0, 1.25, 1.5, 2.0, 0.75];
    let next: number = 1.0;
    for (let i = 0; i < values.length; i++) {
      if (values[i] === this.speed) {
        next = values[(i + 1) % values.length];
        break;
      }
    }
    this.speed = next;
    this.speedLabel = `${next.toFixed(next === 1.0 || next === 2.0 ? 1 : 2)}x`;
    const player: media.AVPlayer | null = this.player;
    if (player) {
      try {
        player.setSpeed(this.speedValue(next));
      } catch (e) {
        // 忽略倍速设置失败
      }
    }
    this.showControls = true;
    this.scheduleHide();
  }

  private speedValue(speed: number): media.PlaybackSpeed {
    if (speed === 1.25) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_25_X;
    }
    if (speed === 1.5) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_50_X;
    }
    if (speed === 2.0) {
      return media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    }
    if (speed === 0.75) {
      return media.PlaybackSpeed.SPEED_FORWARD_0_75_X;
    }
    return media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
  }

  private scheduleHide(): void {
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
    }
    this.hideTimer = setTimeout(() => {
      if (this.playing) {
        this.showControls = false;
      }
    }, 4000);
  }

  private async loadWindowBrightness(): Promise<void> {
    try {
      this.mainWindow = await window.getLastWindow(getContext(this) as common.UIAbilityContext);
      const value: number = this.mainWindow.getWindowProperties().brightness;
      this.windowBrightness = value > 0 ? value : 0.5;
    } catch (e) {
      this.windowBrightness = 0.5;
    }
  }

  private showHint(text: string): void {
    if (this.prefs && !this.prefs.getGestureHint()) {
      return;
    }
    this.hintText = text;
    if (this.hintTimer >= 0) {
      clearTimeout(this.hintTimer);
    }
    this.hintTimer = setTimeout(() => {
      this.hintText = '';
    }, 1200);
  }

  private clamp01(value: number): number {
    if (value < 0) {
      return 0;
    }
    return value > 1 ? 1 : value;
  }

  private controlVisible(key: string, def: boolean): boolean {
    return this.prefs ? this.prefs.isControlVisible(key, def) : def;
  }

  private applyScaleType(): void {
    if (!this.player) {
      return;
    }
    try {
      this.player.videoScaleType = this.fullscreen
        ? media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP
        : media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT;
    } catch (e) {
      // 老版本系统不支持 SCALED_ASPECT 时保持默认
    }
  }

  private async toggleFullscreen(): Promise<void> {
    this.fullscreen = !this.fullscreen;
    this.applyScaleType();
    try {
      const win: window.Window = await window.getLastWindow(getContext(this) as common.UIAbilityContext);
      if (this.fullscreen) {
        await win.setPreferredOrientation(window.Orientation.LANDSCAPE);
        await win.setWindowSystemBarEnable([]);
      } else {
        await win.setPreferredOrientation(window.Orientation.PORTRAIT);
        await win.setWindowSystemBarEnable(['status', 'navigation']);
      }
    } catch (e) {
      // 部分设备不支持方向切换
    }
  }

  private async close(): Promise<void> {
    try {
      const win: window.Window = await window.getLastWindow(getContext(this) as common.UIAbilityContext);
      await win.setPreferredOrientation(window.Orientation.PORTRAIT);
      await win.setWindowSystemBarEnable(['status', 'navigation']);
    } catch (e) {
      // 忽略
    }
    const episode: PlayerEpisode | null = this.currentEpisode();
    this.release();
    if (episode) {
      this.onClose(episode.historyKey, episode.episodeKey, episode.episodeName);
    } else {
      this.onClose('', '', '');
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 视频画面
      XComponent({ id: 'av_player_surface', type: XComponentType.SURFACE, controller: this.surfaceController })
        .width('100%')
        .height('100%')
        .onClick(() => {
          this.showControls = !this.showControls;
          if (this.showControls) {
            this.scheduleHide();
          }
        })
        .gesture(GestureGroup(GestureMode.Parallel, this.playerGesture(), this.longPressGesture()))

      if (this.buffering && this.message.length === 0 &&
        this.controlVisible(PlayerPreferences.KEY_SHOW_BUFFERING, true)) {
        Column() {
          LoadingProgress().width(48).height(48).color(PlayerTheme.accent)
          Text('缓冲中…').fontSize(13).fontColor('#B9BCC8').margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .translate({ y: -90 })
      }

      if (this.message.length > 0) {
        Column({ space: 12 }) {
          Text(this.message).fontSize(14).fontColor('#FF8080').textAlign(TextAlign.Center).padding(24)
          Row({ space: 12 }) {
            Button('重试').fontSize(13).onClick(() => this.createPlayer())
            Button('关闭').fontSize(13).backgroundColor('#333333').onClick(() => this.close())
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }

      // 顶部标题栏
      if (this.showControls) {
        Row() {
          Text('‹')
            .fontSize(28)
            .fontColor('#FFFFFF')
            .width(40)
            .textAlign(TextAlign.Center)
            .onClick(() => this.close())

          Column() {
            Text(this.title)
              .fontSize(15)
              .fontColor('#FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.currentEpisodeName())
              .fontSize(11)
              .fontColor('#B9BCC8')
              .maxLines(1)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.controlVisible(PlayerPreferences.KEY_SHOW_SETTINGS, true)) {
            Text(this.speedLabel)
              .fontSize(13)
              .fontColor('#FFFFFF')
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .onClick(() => this.cycleSpeed())
          }
        }
        .width('100%')
        .padding({ left: 4, right: 12, top: 8 + this.topInset, bottom: 8 })
        .backgroundColor(`rgba(0,0,0,${this.overlayAlpha})`)
        .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -40 })))
      }

      // 手势提示
      if (this.hintText.length > 0) {
        Text(this.hintText)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .backgroundColor('rgba(0,0,0,0.65)')
          .borderRadius(16)
          .position({ x: '50%', y: 80 })
          .translate({ x: '-50%' })
      }

      // 中央按钮
      if (this.showControls && this.message.length === 0) {
        Row({ space: 40 }) {
          if (this.controlVisible(PlayerPreferences.KEY_SHOW_PREVIOUS, true)) {
            Text('⏮')
              .fontSize(30)
              .fontColor(this.index > 0 ? '#FFFFFF' : '#555555')
              .onClick(() => {
                if (this.index > 0) {
                  this.openEpisode(this.index - 1, true);
                }
              })
          }

          if (this.controlVisible(PlayerPreferences.KEY_SHOW_PLAY_PAUSE, true)) {
            Text(this.playing ? '❚❚' : '▶')
              .fontSize(40)
              .fontColor('#FFFFFF')
              .onClick(() => this.togglePlay())
          }

          if (this.controlVisible(PlayerPreferences.KEY_SHOW_NEXT, true)) {
            Text('⏭')
              .fontSize(30)
              .fontColor(this.index < this.episodes.length - 1 ? '#FFFFFF' : '#555555')
              .onClick(() => {
                if (this.index < this.episodes.length - 1) {
                  this.openEpisode(this.index + 1, true);
                }
              })
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .hitTestBehavior(HitTestMode.Transparent)
      }

      // 底部控制栏
      if (this.showControls) {
        Column() {
          Blank()
          Column({ space: 6 }) {
          if (this.controlVisible(PlayerPreferences.KEY_SHOW_PROGRESS, true) ||
            this.controlVisible(PlayerPreferences.KEY_SHOW_TIME, true)) {
            Row({ space: 8 }) {
              if (this.controlVisible(PlayerPreferences.KEY_SHOW_TIME, true)) {
                Text(formatTime(this.currentMs)).fontSize(11).fontColor('#FFFFFF').width(52)
              }
              if (this.controlVisible(PlayerPreferences.KEY_SHOW_PROGRESS, true)) {
                Slider({
                  value: this.currentMs,
                  min: 0,
                  max: this.duration > 0 ? this.duration : 1,
                  style: SliderStyle.OutSet
                })
                  .selectedColor(PlayerTheme.accent)
                  .trackColor('#4A4A55')
                  .layoutWeight(1)
                  .onChange((value: number, mode: SliderChangeMode) => {
                    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                      this.seekTo(value);
                    } else {
                      this.currentMs = value;
                    }
                  })
              }
              if (this.controlVisible(PlayerPreferences.KEY_SHOW_TIME, true)) {
                Text(formatTime(this.duration)).fontSize(11).fontColor('#B9BCC8').width(52).textAlign(TextAlign.End)
              }
            }
            .width('100%')
          }

          Row({ space: 18 }) {
            Text('选集').fontSize(13).fontColor('#FFFFFF')
              .onClick(() => this.showEpisodes = !this.showEpisodes)
            if (this.controlVisible(PlayerPreferences.KEY_SHOW_FULLSCREEN, true)) {
              Text(this.fullscreen ? '退出全屏' : '全屏').fontSize(13).fontColor('#FFFFFF')
                .onClick(() => this.toggleFullscreen())
            }
            Blank()
            if (this.controlVisible(PlayerPreferences.KEY_SHOW_SETTINGS, true)) {
              Text('倍速').fontSize(13).fontColor('#FFFFFF').onClick(() => this.cycleSpeed())
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 12 + this.bottomInset })
        .backgroundColor(`rgba(0,0,0,${this.overlayAlpha})`)
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
        .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 60 })))
      }

      // 选集面板
      if (this.showEpisodes) {
        Column() {
          Row() {
            Text(`选集（${this.index + 1}/${this.episodes.length}）`)
              .fontSize(14)
              .fontColor('#FFFFFF')
              .layoutWeight(1)
            Text('关闭').fontSize(13).fontColor('#B9BCC8').onClick(() => this.showEpisodes = false)
          }
          .width('100%')
          .padding(12)

          List({ space: 8 }) {
            ForEach(this.episodes, (episode: PlayerEpisode, i: number) => {
              ListItem() {
                Row() {
                  Text(episode.episodeName.length > 0 ? episode.episodeName : `第 ${i + 1} 集`)
                    .fontSize(13)
                    .fontColor(i === this.index ? PlayerTheme.accent : '#E8E8EE')
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (i === this.index) {
                    Text('播放中').fontSize(11).fontColor(PlayerTheme.accent)
                  }
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                .backgroundColor(i === this.index ? '#2A2A33' : Color.Transparent)
                .borderRadius(8)
                .onClick(() => {
                  this.openEpisode(i, true);
                  this.showEpisodes = false;
                })
              }
            }, (episode: PlayerEpisode, i: number) => `${i}-${episode.episodeKey}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 8, right: 8, bottom: 12 })
        }
        .width('72%')
        .height('100%')
        .backgroundColor('#1A1A20')
        .position({ x: '28%', y: 0 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }

  private currentEpisodeName(): string {
    const episode: PlayerEpisode | null = this.currentEpisode();
    return episode ? episode.episodeName : '';
  }

  private playerGesture(): GestureType {
    const pan: GestureType = PanGesture({ direction: PanDirection.All, distance: 8 })
      .onActionStart((event: GestureEvent) => {
        this.gestureStartX = event.fingerList.length > 0 ? event.fingerList[0].localX : 0;
        this.gestureStartPosition = this.currentMs;
          this.gestureSeeking = false;
      })
      .onActionUpdate((event: GestureEvent) => {
        if (event.fingerList.length === 0) {
          return;
        }
        const fingerX: number = event.fingerList[0].localX;
        const offsetX: number = event.offsetX;
        if (Math.abs(offsetX) > 12 && (!this.prefs || this.prefs.getGestureSeek())) {
          this.gestureSeeking = true;
          const range: number = this.prefs ? this.prefs.getSeekRangeSeconds() * 1000 : 120000;
          const delta: number = offsetX / this.screenWidth * range;
          this.currentMs = this.clampPosition(this.gestureStartPosition + delta);
          this.showHint(`${formatTime(this.currentMs)} / ${formatTime(this.duration)}`);
        } else if (Math.abs(event.offsetY) > 12) {
          const up: boolean = event.offsetY < 0;
          const step: number = up ? 0.02 : -0.02;
          if (fingerX < this.screenWidth / 2) {
            if (this.prefs && !this.prefs.getGestureBrightness()) {
              return;
            }
            this.windowBrightness = this.clamp01(this.windowBrightness + step);
            if (this.mainWindow) {
              this.mainWindow.setWindowBrightness(this.windowBrightness);
            }
            this.showHint(`亮度 ${Math.round(this.windowBrightness * 100)}%`);
          } else {
            if (this.prefs && !this.prefs.getGestureVolume()) {
              return;
            }
            this.volume = this.clamp01(this.volume + step);
            if (this.player) {
              this.player.setVolume(this.volume);
            }
            this.showHint(`音量 ${Math.round(this.volume * 100)}%`);
          }
        }
      })
      .onActionEnd(() => {
        if (this.gestureSeeking) {
          this.seekTo(this.currentMs);
          this.gestureSeeking = false;
        }
      });
    return pan;
  }

  private longPressGesture(): GestureType {
    const longPress: GestureType = LongPressGesture({ repeat: false, duration: 450 })
      .onAction(() => {
        if (!this.prefs || !this.prefs.getGestureLongPressSpeed() || !this.player) {
          return;
        }
        const value: number = this.prefs.getLongPressSpeed();
        try {
          this.player.setSpeed(this.speedValue(value));
        } catch (e) {
        }
        this.showHint(`倍速 ${value.toFixed(1)}x`);
        this.showControls = true;
      })
      .onActionEnd(() => {
        if (!this.prefs || !this.prefs.getGestureLongPressSpeed() || !this.player) {
          return;
        }
        try {
          this.player.setSpeed(this.speedValue(this.speed));
        } catch (e) {
        }
        this.hintText = '';
      });
    return longPress;
  }

  private clampPosition(value: number): number {
    const max: number = this.duration > 0 ? this.duration : 0;
    if (value < 0) {
      return 0;
    }
    return value > max ? max : value;
  }
}
