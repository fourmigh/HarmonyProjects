# 影视浏览器（WebFilm · HarmonyOS）

只用来看 **茶杯狐（1cbh.cc）** 的鸿蒙网页壳：原生底部导航（栏目从网页读取）+ ArkWeb `Web` 组件，
隐藏原站顶部导航、公告、广告、页脚和下载推广，只保留影片列表与播放器。

对应 Android 版 `AndroidProjects/WebFilm`，结构与功能一一对齐，**播放器由 Media3 换成系统 AVPlayer**。

> 仅建议自用安装，不建议上架华为应用市场。App 只做网页封装和本地临时缓存/下载，
> 视频内容由站点提供，版权归其合法持有人所有。

## 功能

- **底部栏目动态读取**：从原站导航解析「首页 / 电影 / 电视剧 / 综艺 / 动漫 / 短剧…」，
  按栏目名自动匹配图标
- **可配置底部栏**：在「我的 → 栏目」勾选栏目、长按拖动调整顺序、调整浮层透明度；
  透明度范围 0%～100%，同时作用于底部导航栏和播放器标题栏，播放中调整也会立即生效；
  默认一个都不勾选，一个栏目都没选时主界面显示搜索页
- **搜索首页**：没有勾选栏目时，主界面显示居中的搜索框，底部只有「我的」；
  搜索后加载站点搜索结果页
- **精简页面**：隐藏原站 header、公告条、页脚、广告位、下载 App 推广（与 Android 版同一套 CSS/JS）
- **半透明底部栏**：页面延伸到底部栏后面，注入 `body padding-bottom`，滚到底时内容不被遮挡
- **广告拦截**：隐藏广告位、`onInterceptRequest` 拦截 `ads.min.css`（不拦 `/iyads/js` 等播放器依赖脚本）
- **站外拦截**：`onLoadIntercept` 只允许当前站点根域名，其他主框架跳转、弹窗全部拦截
- **全屏横屏**：播放页全屏按钮切换横屏并隐藏系统状态栏 / 导航栏，退出恢复竖屏
- **观看历史**：每部剧一条记录，展开后按集号显示所有集；当前集有时钟标记；
  记录会记住上次使用的播放器，点击直接续播，长按弹出播放方式菜单；
  第一次打开播放页时自动预填当前线路的所有集
- **系列电影自动整合**：看了一部系列电影后，后台用 TMDb 查出整个系列，
  再去站点搜索每部电影的地址，像电视剧一样合并成一条历史，展开就是各部电影
- **打开即下载 / 优先本地**：打开某一集时创建下载任务；有本地分片时播放本地重写后的 m3u8，
  没有则在线播放并继续下载（鸿蒙没有 Media3 的强制「只播本地」，这里做了降级）
- **下载优先级**：当前播放的集自动插队，其他下载暂时暂停；当前集完成后恢复原来的队列
- **移动网络下载**：设置里默认关闭，只允许 WiFi 下载；播放等待页可临时使用移动网络
- **视频下载**：每集可下载、暂停、继续、删除；同一条进度条上浅色显示下载进度、实色显示观看进度
- **WiFi 自动下载**：默认开启；点击播放、回到前台、播放器切集时检查当前集和下一集
- **主题颜色**：设置里可选强调色，App 主色和播放器进度条、控制按钮同步
- **缓存管理**：设置里显示网页缓存、视频缓存占用，支持清除
- **网页播放器禁用**：默认播放器不是「App 内」时，隐藏网页播放器，避免返回后自动播放
- **流量统计**：「我的 → 流量」查看今日 / 本周 / 本月用量和当前网络（WiFi / 移动数据）
- **外部播放器**：从播放页解析真实 m3u8，可交给 MX Player、VLC 等外部应用
- **播放方式菜单**：点线路里的某一集，可选「App 内播放 / AVPlayer / 外部播放器 / 复制链接」
- **AVPlayer 播放器**：内置播放页，支持进度条、倍速、全屏、横竖屏、手势
- **默认播放器接管**：默认是 AVPlayer；网页里点线路、集数、立即播放会直接交给对应播放器
- **可改域名**：站点换域名时在「我的 → 设置」里修改，无需重新打包

## 工程结构

```
WebFilm/
├── entry/        # 主 App（HAP）：Web 组件、搜索首页、底部栏目、历史、设置、播放器入口
├── traffic/    # 可复用流量统计 HAR：查询、面板 UI、文案
└── build-profile.json5 / oh-package.json5 / hvigorfile.ts
```

播放器来自同级的独立工程 `../PlayerKit/player`，通过 `srcPath` 引用：

```
PlayerKit/
└── player/     # AVPlayer、默认播放器、播放方式菜单、观看历史、视频缓存与下载
```

系列电影数据来自同级的独立工程 `../MovieDb/series`：

```
MovieDb/
└── series/     # TMDb 系列查询、标题清洗、本地缓存
```

TMDb 的 API Key 通过环境变量 `TMDB_API_KEY` 提供，构建时由 `hvigorfile.ts` 生成
`entry/src/main/ets/config/TmdbKey.ets`（已 gitignore），代码读取该文件：

1. 打开 <https://www.themoviedb.org/settings/api>（登录 TMDb 账号，进入 API 设置页）；
2. 复制 **「API 密钥（API Key）」** 这一项（v3 auth，32 位十六进制）；
   **不要**使用 **「API 读访问令牌（API Read Access Token）」**，那是 v4 Bearer Token，
   本项目请求方式是 `?api_key=...`；
3. 设置用户环境变量：
   ```powershell
   setx TMDB_API_KEY "你的API密钥"
   ```
4. 重启 DevEco Studio / 终端后构建；`TmdbKey.ets` 会自动生成，不需要手动创建。
   模板见 `entry/src/main/ets/config/TmdbKey.example.ets`。

控件来自同级的独立工程 `../ArkUIWidgets/`：

- `theme`：集中维护控件配色，`WidgetTheme` / `WidgetKeys` / `applyTheme()`；
- `segmented/widgettheme`：N 选一控件 `SegmentedControl`；
- `bottom-nav`：图标 + 文字的底部导航 `BottomNavBar`；
- `multi-progress`：多段进度条 `MultiProgressBar`。

### app 内部结构

```
entry/src/main/ets/
├── entryability/EntryAbility.ets   # 入口 Ability、沉浸式系统栏
├── pages/Index.ets                 # 主页面：Web + 底部栏 + 搜索 + 我的 + 播放器
├── ui/MineScreen.ets               # 我的：历史 / 栏目 / 流量 / 设置
├── data/SettingsStore.ets          # 域名、广告开关、栏目配置、透明度
├── model/Models.ets                # VideoLine / NavItem / PageMeta / SiteCandidate
└── web/
    ├── PageInjector.ets            # CSS / JS 注入（与 Android 版逐字一致）
    ├── BrowserController.ets       # 网页壳控制器：导航、线路、历史、下载、系列整合
    ├── SiteMovieSearcher.ets       # 站点搜索、候选过滤、画质排序
    └── PlayPageResolver.ets        # 直接请求播放页、解析并验证 m3u8
```

`traffic/` 对外提供两层：

- `TrafficStore`：读取 uid 累计流量、按天增量记录、汇总今日/本周/本月、网络类型；
- `TrafficPanel`：汇总卡片 + 本月每日列表。

`player/` 对外提供：

- `AVPlayerPage`：内置播放页；`PlayerLauncher`：外部播放器 / 复制链接；
- `PlayerPreferences` + `AVPlayerSettingsScreen` + `PlayerGestureSettingsScreen`；
- `PlaybackMethodDialog`：播放方式菜单；
- `PlayerProgressBus` / `PlayerRepairBus`：进度回传与源修复；
- `PlayerVideoCache` / `PlayerDownloads`：HLS 缓存与离线下载；
- `history/`：`HistoryEntry` / `HistoryStore` / `HistoryPanel`。

模块的 `module.json5` 声明了 `INTERNET`、`GET_NETWORK_INFO`
（`player` 还声明 `KEEP_BACKGROUND_RUNNING`），构建时自动合并到主 App。

## 构建与安装

鸿蒙工程用 DevEco Studio 26 / `hvigorw` 构建，用 `hdc` 安装：

```powershell
# 在仓库根目录
.\sync-modules.ps1               # 改过模块源码后先同步
.\install.bat WebFilm            # debug
.\install.bat WebFilm release    # release
```

或单独构建：

```powershell
cd WebFilm
hvigorw.bat --mode module -p product=default assembleHap
# HAP: entry/build/default/outputs/default/entry-default-signed.hap
# 未签名时为 app-default-unsigned.hap
```

- `targetSdkVersion` 为 `26.0.1`，`compatibleSdkVersion` 为 `5.0.0(12)`，`bundleName org.caojun.webfilm`
- 签名使用 DevEco Studio 的自动签名或个人调试证书；仓库不提交 `*.p12 / *.cer / *.p7b`
- 首次在真机运行需要在「设置 → 关于本机」连点版本号开启开发者模式，
  并在 DevEco Studio 里完成自动签名
- 若修改过 `PlayerKit` / `MovieDb` / `ArkUIWidgets` 的源码，先运行
  `.\sync-modules.ps1`（复制本地 HAR 到 `oh_modules`，避免 ohpm 的符号链接被安全软件拦截）

## 站点适配说明

站点是 Maccms 风格的定制模板，页面结构改版时主要改这几个地方：

### 1. 页面精简：`web/PageInjector.ets`

- `CSS_RULES`：隐藏原站顶部导航 `.myci-header__top`、页脚、`iyads` 广告、PC 侧栏；
- `INJECT_JS`：按文本隐藏「公告通知」「下载 App」等推广，并把 `target="_blank"`
  改成当前页打开（否则点击影片没反应）；
- 选择器失效时，在 DevEco Studio 里用 `Web` 的调试能力（`chrome://inspect` 类似入口）
  找到新的 class 后替换。脚本与 Android 版逐字一致，可互相复制。

### 2. 底部栏目：`PageInjector.EXTRACT_NAV_JS`

- 扫描 `.myci-header__menu a`、`.cms-seo006-h5-header a` 等原站导航链接；
- 按路径去重，只保留站内链接，通过 `AndroidBridge.onNav` 回传；
- 栏目名按关键词映射图标（首页 / 电影 / 电视剧 / 综艺 / 动漫 / 短剧 / 资讯 / 专题）；
- 结果缓存在 `preferences`，启动时先用缓存、首页加载后再刷新；
- 站点改导航结构时，调整这段选择器即可。

> JS 桥接对象名仍是 **`AndroidBridge`**，这样 Android 版的注入脚本可以 100% 直接复用。

### 3. 视频地址解析：`PageInjector.EXTRACT_LINES_JS`

播放页把线路放在全局变量 `temLineList` 中，`file` 字段格式为：

```
3 位随机前缀 + Base64(URL 编码后的地址)
58jaHR0cHM6...  ->  aHR0cHM6...  ->  https%3A%2F%2F...  ->  https://...
```

脚本也支持从 `temPlayRenderCode` 的 iframe `url=` 参数兜底。
站点若更换播放器模板，需要同步调整这段解析逻辑。

### 4. 网页播放器禁用：`PageInjector.DISABLE_WEB_PLAYER_JS`

默认播放器不是「App 内」时，在页面加载完成时注入：

- 移除或停用播放器 iframe（`dxfbk`、`player` 等）；
- 隐藏 `.myci-player`、`.aliplayer-box`、`#custom_player_box`；
- 重写 `HTMLMediaElement.prototype.play`，阻止页面自动播放；
- 用 `MutationObserver` 清理后插入的播放器元素；
- 保留 `temLineList` 和集数列表，不影响线路解析。

### 5. 系列电影整合：`BrowserController` + `MovieDb` + `SiteMovieSearcher`

电影播放入口（默认选集 `0`）会触发一次后台识别：

1. `SeriesResolver` 用标题查 TMDb，拿到 `belongs_to_collection` 和合集下所有电影；
2. `SiteMovieSearcher` 请求站点的 `/public/auto/search1.html?keyword=片名`，
   解析 `/v/{videoId}/{sid}` 的所有候选，过滤「解说 / 预告 / 花絮」，
   按画质排序：`4K > 1080P/蓝光 > HD > 720P > 标清 > 未知`；
3. 每部电影写入同一条系列历史：`key = s:{tmdbId}`，`episodes` 的 key 是 `videoId`，
   `order` 记录上映顺序；
4. `PlayPageResolver` 逐个请求 `/p/{videoId}/{sid}/0`，从页面源码的 `temLineList`
   解出 m3u8，再用 `Range: bytes=0-31` 验证状态 200/206 且内容以 `#EXTM3U` 开头；
5. 历史展开后每部电影是一集，复用电视剧的展开、进度、下载、删除 UI。

- 识别结果缓存在 `preferences`（按清洗后的标题）；
- 每部电影只写入一个最终选中的 `videoId`；
- 全部候选都不可用时保留画质最高的候选，并标记「源失效」；
- 下载失败或播放发现源失效时，`PlayerRepairBus` 会让宿主自动重新搜索、验证、
  替换历史源并重新播放。

站点改搜索接口时，只需要改 `SiteMovieSearcher`。

## 已知限制（鸿蒙版）

- **离线播放只在下载完成后生效**：鸿蒙 `AVPlayer` 的 `url` 只接受 `http(s)://` 或 `fd://`，
  不能直接播放 `file://` m3u8；当前用本地 HTTP 服务（`LocalMediaServer`）把下载好的
  `index.m3u8` 和分片以 `http://127.0.0.1:1808x/...` 提供给播放器。
  下载未完成时仍然在线播放 + 后台下载，还不是 Android 那种「只读本地、边下边播」；
- **HLS 下载能力有限**：只处理标准 m3u8 / ts / m4s 与 AES-128 密钥，`#EXT-X-MAP`、
  多码率自适应、DRM 等线路可能下载失败，失败时会在历史里显示并支持重新下载；
- **后台下载不是前台服务**：App 被系统清理后下载中止，下次打开可继续；
- **外部播放器可能 403**：部分 CDN 校验 `Referer`，外部播放器不带站点 Referer 时无法播放；
  此时请继续用站内播放，或复制链接到支持自定义请求头的播放器；
- **投屏依赖外部应用**：App 自身不实现 DLNA，通过系统选择支持投屏的播放器完成；
- **iframe 内广告无法完全隐藏**：跨域 iframe 不受页面 CSS 影响，只能靠禁止新窗口；
- **跨域 iframe 线路无法记录进度**：主文档读不到 `<video>` 时只记录集数；
- **域名可改但路径规则固定**：分类路径来自网页导航；读取失败时只保留「首页」；
- **底部栏显示数量随屏幕变化**：勾选超过当前屏幕能放下的数量时，底部只显示排序靠前的部分；
- **流量统计是增量记录**：鸿蒙没有按天查询历史流量的系统 API，`TrafficStore` 在每次刷新时
  把 uid 累计值的增量写进当天记录，因此首次启动前、App 未运行期间的数据无法补录；
  4G / 5G 也无法拆分，只显示「移动数据」；
- **系列电影依赖 TMDb**：需要能访问 `api.tmdb.org`；查不到合集的电影按普通电影显示；
- **m3u8 预取可能失败**：个别线路的播放页结构或防盗链不同，解析不到时保留播放页地址，
  点开后再由 WebView / 播放器接管；
- **站点改版会失效**：所有适配都集中在 `PageInjector.ets`，便于快速修复。

## 技术要点

- 单页面（`@Entry Index`）+ 常驻 ArkWeb `Web` 组件；
- 开启 JS / DOM Storage / 第三方 Cookie / 混合内容，保证第三方解析播放器能工作；
- `javaScriptProxy` 注册 `AndroidBridge`，回传页面标题、m3u8 线路和网页导航；
- `onInterceptRequest` 拦截 `ads.min.css`；`onLoadIntercept` 拦截站外主框架跳转；
- 底部栏目顺序、勾选、透明度存 `preferences`，数量按屏幕宽度计算（最多 5 个）；
- 栏目排序用长按拖动手柄（`ForEach.onMove`），与 Android 版一致；勾选和排序后底部导航即时刷新；
- 启动与返回目标取排序后的第一个勾选栏目；
- 可选播放器：`AVPlayer`（默认）/ 网页 / 外部播放器；
- 观看进度：Web 播放时读取主文档 `<video>`，AVPlayer 播放时读取 `timeUpdate`，
  都写入同一份历史，同一集不同线路共用进度；
- 每条历史记录 `lastPlayer`（web / avplayer / external）和当前线路 m3u8：
  点击历史直接用上次的播放器；长按历史弹出播放方式菜单；
- 系列电影识别后，整个系列存成一条历史，`episodes` 的 key 是每部电影的 `videoId`，
  `EpisodeProgress.order` 决定「第几部」，和电视剧完全同构；
- 控件配色集中在 `ArkUIWidgets/theme` 的 `applyTheme()`，强调色变化后立即刷新；
- 页面延伸到底部栏后面，通过注入 `body { padding-bottom }` 让内容能滚到导航栏上方；
- 历史记录用 `preferences` + JSON，最多 100 条。

## 与 Android 版的差异速查

| 能力 | Android | HarmonyOS |
|---|---|---|
| 网页容器 | `android.webkit.WebView` | ArkWeb `Web` |
| 注入 | `evaluateJavascript` | `WebviewController.runJavaScript` |
| 桥接 | `addJavascriptInterface` | `javaScriptProxy`（名字仍为 `AndroidBridge`） |
| 播放器 | Media3 ExoPlayer | AVPlayer（`@kit.MediaKit` + `XComponent`） |
| 下载 | Media3 `DownloadManager` | 自研 HLS 分片下载器 |
| 缓存播放 | `CacheDataSource` / `LocalCacheDataSource` | 下载完成后由 `LocalMediaServer` 提供 `http://127.0.0.1` 本地流 |
| 存储 | `SharedPreferences` | `@ohos.data.preferences` |
| 流量 | `NetworkStatsManager`（按天 bucket） | `NetworkKit statistics` uid 累计值 + 每日增量 |
| 前台下载 | 前台服务 + 通知 | 普通异步任务（未做常驻通知） |
