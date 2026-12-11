# PlayerKit

独立的 ArkUI 播放器工程（对应 Android 的 `PlayerKit`），一个模块 `player`，
同时包含播放能力与观看历史。

**鸿蒙没有 Google Media3，本模块用系统原生 `AVPlayer`（`@kit.MediaKit`）实现**，
对应 Android 的 `Media3PlayerActivity` / `Media3 设置`。

## 模块

| 模块 | 包名 | 说明 |
|---|---|---|
| `player/` | `@caojun/player` | AVPlayer 播放页、默认播放器设置、播放方式菜单、观看历史、视频缓存与下载 |

依赖同级的 `../ArkUIWidgets/`：

- `@caojun/widgets-theme`：控件配色；
- `@caojun/widgets-segmented-widgettheme`：默认播放器设置用的 `SegmentedControl`；
- `@caojun/widgets-multi-progress`：观看历史的双进度条。

## 包结构

```
player/src/main/ets/
├── AVPlayerPage.ets              # AVPlayer 播放页（进度、倍速、选集、手势、缓存）
├── Models.ets                    # PlayerType / PlayerEpisode / PlaybackChoice
├── PlayerPreferences.ets         # 默认播放器、主题色、自动下载、控制栏、手势
├── PlayerLauncher.ets            # 外部播放器、复制链接
├── PlaybackMethodDialog.ets      # 播放方式菜单（App 内 / AVPlayer / 外部 / 复制）
├── AVPlayerSettingsScreen.ets    # 「AVPlayer 设置」：控制栏按钮开关
├── PlayerGestureSettingsScreen.ets # 「手势与播放」：亮度、音量、快进、长按倍速
├── PlayerProgressBus.ets         # 播放进度回传宿主
├── PlayerRepairBus.ets           # 源失效时请求宿主重新搜索
├── PlayerOverlaySettings.ets     # 浮层透明度（与底部导航栏共用）
├── PlayerTheme.ets               # 播放器配色
├── PlayerVideoCache.ets          # 播放/下载共用缓存（filesDir/avplayer，不自动淘汰）
├── PlayerDownloads.ets           # HLS 分片下载器（替代 Media3 DownloadManager）
├── LocalMediaServer.ets          # 本地 HTTP 服务：把下载好的 m3u8/分片提供给 AVPlayer
└── history/
    ├── HistoryEntry.ets          # 历史条目、每集进度、可用线路
    ├── HistoryStore.ets          # preferences 读写、预填集、进度合并
    └── HistoryPanel.ets          # 历史列表 UI、展开集、下载状态、双进度条
```

## 播放器命名对照

| Android | HarmonyOS |
|---|---|
| `Media3PlayerActivity` | `AVPlayerPage` |
| `Media3SettingsScreen` | `AVPlayerSettingsScreen` |
| `PlayerType.MEDIA3` / `"media3"` | `PlayerType.AVPLAYER` / `"avplayer"` |
| `Media3 设置` | `AVPlayer 设置` |
| `filesDir/media3` | `filesDir/avplayer` |

## AVPlayer 播放页

- 画面用 `XComponent`（`XComponentType.SURFACE`）渲染；`surfaceId` 必须在 AVPlayer
  进入 `initialized` 状态后绑定，再 `prepare()`，否则只有声音没有画面；
- 支持 HLS（`.m3u8`）与普通 MP4；当前通过 `player.url` 播放网络地址。
  自定义 `Referer`/UA 需要 `media.createMediaSourceWithUrl`，但该接口在部分版本会返回 401，
  因此暂未启用，遇到 CDN 防盗链会显示播放错误；
- 控制栏全部由 ArkUI 自己实现：标题栏、播放/暂停、上一集/下一集、进度条、时间、倍速、全屏、选集；
  各按钮是否显示由「AVPlayer 设置」里的开关决定；
- 视频缩放：竖屏 `VIDEO_SCALE_TYPE_SCALED_ASPECT`（保持比例、上下黑边），
  横屏全屏 `VIDEO_SCALE_TYPE_FIT_CROP`（铺满并裁切）；
- 横屏全屏时隐藏系统状态栏与导航栏（`window.setWindowSystemBarEnable([])`），退出恢复；
- 手势：横向滑动快进/快退、右侧上下滑调音量、左侧上下滑调亮度（`window.setWindowBrightness`）；
  长按临时倍速、手势提示可在「手势与播放」里开关；
- 播放进度每 5 秒通过 `PlayerProgressBus` 回传宿主，写入同一份观看历史；
- 下载完成的集通过 `LocalMediaServer`（`http://127.0.0.1:1808x`）播放本地文件；
  未下载完成时在线播放并继续后台下载。

## 观看历史

`HistoryPanel` 只负责显示，数据与动作由宿主提供：

```ts
HistoryPanel({
  entries: this.history,
  revision: this.revision,
  lookup: {
    progress: (url: string) => this.downloads.progressOf(url),
    state: (url: string) => this.downloads.taskOf(url)?.state ?? ''
  },
  onOpen: (entry: HistoryEntry) => { /* 按 lastPlayer 续播 */ },
  onLongPress: (entry: HistoryEntry) => { /* 弹播放方式菜单 */ },
  onOpenEpisode: (entry, episodeKey) => { /* 打开指定集 */ },
  onDownloadEpisode: (entry, episodeKey) => { /* 下载指定集 */ },
  onPauseDownload: (entry, episodeKey) => { /* 暂停 */ },
  onResumeDownload: (entry, episodeKey) => { /* 继续 */ },
  onRemoveDownload: (entry, episodeKey) => { /* 删除下载 */ },
  onRemove: (entry) => { /* 删除整部剧 */ },
  onClear: () => { /* 清空历史 */ }
})
```

- 每部剧一条记录，展开后按集名数字顺序显示所有集；
  系列电影也存成一条记录，`episodes` 的 key 是每部电影的 `videoId`，
  按 `EpisodeProgress.order`（上映顺序）显示；
- 当前集有时钟标记；
- 同一进度条上用浅色显示下载进度、实色显示观看进度；
- 每集的下载图标随状态变化：下载 / 暂停 / 继续 / 重试 / 删除；
- 删除、清空、删除下载由宿主二次确认（当前 `WebFilm` 直接执行，可再加确认框）。

`HistoryStore` 提供的接口与 Android 版一致：
`load / record / updateProgress / setCurrentEpisode / updatePage / setLastPlayer /
setVideoUrl / fillVideoUrl / remove / clear / seedEpisodes / removeEpisode /
setEpisodeInvalid / replaceEpisodeSource / setSeries / upsertSeriesEntry`。

## 视频缓存与下载

鸿蒙没有 Media3 的 `DownloadManager` / `CacheDataSource`，本模块自己实现 HLS 下载：

- `PlayerVideoCache`：目录 `filesDir/avplayer`，不自动淘汰，需要在设置里手动清空；
- `PlayerDownloads`：
  - 拉取 `.m3u8`，支持嵌套主播放列表（`#EXT-X-STREAM-INF`）；
  - 解析分片与 `#EXT-X-KEY`（AES-128），把分片和密钥下到本地；
  - 每下完一个分片就重写本地 `index.m3u8`（只包含已下载的分片），实现「边下边播」；
  - 全部完成后补 `#EXT-X-ENDLIST`；
  - `focus(url)`：当前播放的集插队，其他任务暂停，当前集完成后恢复；
  - `pause / resume / remove / enqueue / progressOf / taskOf / list`；
- `WebFilm` 的 `BrowserController.ensureDownload()` 在打开某一集时创建任务；
  `autoDownloadOnWifi()` 在打开播放器、播放器切集、播放完成、关闭播放器时检查网络，
  下载历史里每部剧的当前集和下一集（WiFi / 有线都算；纯移动网络需开启开关）；
- 移动网络默认不下载（`downloadOnMobileData = false`），播放页可临时允许。

> 播放列表重写为**相对路径**分片，由 `LocalMediaServer` 在
> `http://127.0.0.1:1808x/<缓存目录>/index.m3u8` 提供；下载完成会写 `.complete` 标记，
> 重启 App 后仍能识别本地完整缓存。
> 部分线路（例如带 `#EXT-X-MAP` 或非常规 m4s）可能不被鸿蒙 HLS 解析器接受，
> 此时会回退在线播放，可在设置里删除该集重新下载。

## 默认播放器与播放方式

- `PlayerPreferences.getDefaultPlayer()`：默认是 `avplayer`，可选 `web` / `external`；
- 网页里点线路、集数、立即播放时，`WebFilm` 的 `PageInjector.HOOK_PLAY_JS` 调用
  `AndroidBridge.onPlayClick`，宿主据此决定是否接管；
- `PlaybackMethodDialog` 提供「App 内 / AVPlayer / 外部播放器 / 复制链接」；
- 默认播放器选中 AVPlayer 后，长按 AVPlayer 选项进入「AVPlayer 设置」，
  单独开关控制栏按钮；设置页底部可进入「手势与播放」。

## 播放进度回传

```ts
import { PlayerProgressBus } from '@caojun/player';

PlayerProgressBus.register({
  onProgress: (historyKey, episodeKey, positionMs, durationMs) => { /* 写历史 */ },
  onEpisodeChanged: (historyKey, episodeKey, episodeName) => { /* 更新当前集 */ },
  onCompleted: (historyKey, episodeKey) => { /* 触发下一集下载 */ }
});
```

`PlayerRepairBus` 让宿主在源失效/下载失败时重新搜索并替换，PlayerKit 不直接依赖站点。

## 构建

```powershell
cd PlayerKit
hvigorw.bat --mode module -p module=player@default assembleHar
```

WebFilm 通过 `build-profile.json5` + `oh-package.json5` 引用：

```json5
// WebFilm/build-profile.json5
{ "name": "player", "srcPath": "../PlayerKit/player" }

// WebFilm/entry/oh-package.json5
"@caojun/player": "file:../../PlayerKit/player"
```

## 限制

- 本地播放不是「边下边播」：只有下载完成的集才通过本地 HTTP 服务播放，
  未完成时在线播放 + 后台下载；
- 没有投屏/DLNA，外部播放器走 `startAbility`（`ohos.want.action.viewData`）；
- 后台下载使用普通任务，App 被系统清理后不会续传（Android 版有前台服务）；
- 控制栏支持按设置隐藏按钮；字幕、循环、随机、VR 等 Media3 专属能力没有实现；
- 受 `player.url` 限制暂不支持自定义 `Referer`，部分 CDN 可能 403；
- 播放进度回传间隔为 5 秒，切集/退出时立即补写一次。
