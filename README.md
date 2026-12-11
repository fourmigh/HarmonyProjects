# HarmonyProjects

鸿蒙（HarmonyOS NEXT / API 12）工作区仓库，对应 Android 工作区的 `WebFilm` 及其依赖模块，
结构与 `AndroidProjects` 保持一一对应：业务 App 只保留页面与网页适配逻辑，
播放器、系列电影、通用控件、流量统计仍拆成可复用的 **HAR**（Harmony Archive）模块。

> 只建议自用安装，不建议上架华为应用市场。App 只做网页封装和本地临时缓存/下载，
> 视频内容由站点提供，版权归其合法持有人所有。

## 与 Android 版本的对应关系

| AndroidProjects | HarmonyProjects | 说明 |
|---|---|---|
| `WebFilm/entry` | `WebFilm/entry` | 主 HAP：Web 组件、搜索首页、底部栏目、我的、历史、设置 |
| `WebFilm/traffic` | `WebFilm/traffic` | 流量统计 HAR：`TrafficStore` + `TrafficPanel` |
| `PlayerKit/player` | `PlayerKit/player` | 播放器 HAR：**AVPlayer**（替代 Media3）、观看历史、边下边播与离线下载 |
| `MovieDb/series` | `MovieDb/series` | TMDb 系列电影查询与缓存 HAR |
| `ComposeWidgets` | `ArkUIWidgets` | ArkUI 通用控件（theme / segmented / bottom-nav / multi-progress） |

命名对照：

- Android 的 **Media3** → 鸿蒙的 **AVPlayer**：类名 `AVPlayerPage`、`AVPlayerSettingsScreen`，
  设置项显示「AVPlayer」，长按打开「AVPlayer 设置」，枚举值 `PlayerType.AVPLAYER`；
- 缓存目录 `filesDir/media3` → `filesDir/avplayer`；
- `SharedPreferences` → `@ohos.data.preferences`（键名与 Android 版尽量保持一致，便于对照排查）；
- `Jetpack Compose` → `ArkUI`（`@Component` / `@State` / `@Builder`）。

## 目录总览

| 目录 | 角色 | 说明 |
|---|---|---|
| `WebFilm/` | 主工程 | 影视浏览器（茶杯狐网页壳）：底部栏目从网页导航读取，可勾选 / 排序 / 调透明度；搜索首页、观看历史、系列电影整合、边下边播与离线下载；详见其 [README.md](WebFilm/README.md) |
| `MovieDb/` | 数据模块 | `series`：TMDb 合集查询 + 本地缓存，WebFilm 用它把系列电影合并成一条历史；详见其 [README.md](MovieDb/README.md) |
| `ArkUIWidgets/` | 控件库 | 工作区级 ArkUI 控件：`theme`（统一配色）、`segmented`（N 选一分段选择器）、`bottom-nav`（图标 + 文字底部导航）、`multi-progress`（多段进度条）；详见其 [README.md](ArkUIWidgets/README.md) |
| `PlayerKit/` | 播放器库 | `player`：AVPlayer 播放、默认播放器设置、播放方式菜单、观看历史、视频缓存与离线下载；详见其 [README.md](PlayerKit/README.md) |
| `install.bat` | 脚本 | 构建并安装：`.\install.bat WebFilm`、`.\install.bat WebFilm release` |
| `sync-modules.ps1` | 脚本 | 把本地 HAR 源码复制到各模块 `oh_modules/@caojun/`，替代 ohpm 的符号链接（安全软件拦截重解析点时使用） |

每个 HAR 工程结构固定：

```
WebFilm|PlayerKit|MovieDb|ArkUIWidgets/
├── build-profile.json5   # 模块声明
├── oh-package.json5      # 包名与依赖
├── hvigorfile.ts         # harTasks
└── <模块>/
    ├── build-profile.json5
    ├── oh-package.json5
    ├── hvigorfile.ts
    ├── Index.ets          # 对外导出
    └── src/main/
        ├── module.json5   # type: har
        └── ets/           # ArkTS 源码
```

## 跨工程引用

鸿蒙用 `build-profile.json5` 的 `srcPath` 挂载外部模块，等价于 Android 的
`project(":x").projectDir = file("../...")`。

`WebFilm/build-profile.json5`：

```json5
"modules": [
  { "name": "app", "srcPath": "./app" },
  { "name": "traffic", "srcPath": "./traffic" },
  { "name": "player", "srcPath": "../PlayerKit/player" },
  { "name": "series", "srcPath": "../MovieDb/series" },
  { "name": "widgets_theme", "srcPath": "../ArkUIWidgets/theme" },
  { "name": "widgets_bottom_nav", "srcPath": "../ArkUIWidgets/bottom-nav" }
]
```

模块间依赖写在各自的 `oh-package.json5`，用相对路径 `file:` 引用（等价于 Gradle 的 `implementation(project(":x"))`）：

```json5
"dependencies": {
  "@caojun/player": "file:../../PlayerKit/player",
  "@caojun/widgets-theme": "file:../../ArkUIWidgets/theme"
}
```

在 DevEco Studio 里打开 `WebFilm` 时，会像 Android Studio 一样把外部 HAR 一起加载编译。

## 快速开始

1. 安装 **DevEco Studio 26.0.1**（自带 HarmonyOS SDK 26 / hvigor 6.26.22 / ohpm / hdc），用华为账号登录。
2. 打开 `WebFilm` 工程（**打开 `WebFilm` 目录，不是 `WebFilm\app`**），等待同步。
3. 在 `File → Project Structure → Project → Signing Configs` 勾选 **Automatically generate signature**，
   连接鸿蒙手机（开启 USB 调试）即可直接运行。
4. 修改过 `PlayerKit` / `MovieDb` / `ArkUIWidgets` 里的模块源码后，先同步本地模块：

   ```powershell
   .\sync-modules.ps1
   ```

   它把本地 HAR 源码复制到各模块的 `oh_modules/@caojun/` 下，代替 ohpm 的符号链接。
   （部分安全软件会拦截 Windows 重解析点，导致 ohpm 安装本地依赖失败。）
5. 命令行构建 / 安装：

   ```powershell
   .\install.bat WebFilm
   .\install.bat WebFilm release
   ```

   或单独构建：

   ```powershell
   cd WebFilm
   hvigorw.bat --mode module -p product=default assembleHap
   # HAP: entry/build/default/outputs/default/entry-default-signed.hap
   # 未签名时为 entry-default-unsigned.hap
   ```

- 工程 `targetSdkVersion` 为 `26.0.1`，`compatibleSdkVersion` 为 `5.0.0(12)`（最低 HarmonyOS NEXT 5.0）。
- 签名使用 DevEco Studio 的自动签名或个人调试证书；仓库不提交 `*.p12 / *.cer / *.p7b`。
- `WebFilm/hvigor/hvigor-config.json5` 显式声明了 `@ohos/hvigor 6.26.22` 依赖，并用 `WebFilm/.npmrc`
  指向华为仓库 `https://repo.harmonyos.com/npm/`（本机默认 npm 源没有这些包，且 hvigor 自带的
  tools 目录链接在部分安全软件下会失败）。
- 如果修改了 `PlayerKit` / `MovieDb` / `ArkUIWidgets` 源码，构建前先运行 `.\sync-modules.ps1`，
  它会把本地 HAR 源码复制到各模块 `oh_modules/@caojun/`（避免 ohpm 符号链接被 360 等拦截）。

## TMDb API key

Android 和鸿蒙**共用同一个环境变量** `TMDB_API_KEY`，key 不写进代码、不提交仓库。

获取位置：

1. 打开 <https://www.themoviedb.org/settings/api>（登录 TMDb 账号，进入 API 设置页）；
2. 复制 **「API 密钥（API Key）」**（v3 auth，32 位十六进制）；
   **不要**复制 **「API 读访问令牌（API Read Access Token）」**——那是 v4 Bearer Token，
   本项目使用 `?api_key=...` 方式请求；
3. 设置用户环境变量（设置后需要重启 IDE / 终端）：
   ```powershell
   setx TMDB_API_KEY "你的API密钥"
   ```

两端读取方式：

- Android：`app/build.gradle.kts` 读取 `System.getenv("TMDB_API_KEY")`，注入 `BuildConfig.TMDB_API_KEY`；
- 鸿蒙：`WebFilm/hvigorfile.ts` 在构建时读取同一环境变量，生成
  `entry/src/main/ets/config/TmdbKey.ets`（已被 `.gitignore` 忽略），
  `BrowserController` 通过 `import { TMDB_API_KEY } from '../config/TmdbKey'` 使用。

## 给 AI 助手的提示

在这个工作区做开发时，请遵守以下约定：

- **结构与 AndroidProjects 对齐**：模块名、类名、键名尽量与 Android 版一一对应，
  改一处逻辑时两边仓库都要检查，避免行为漂移。
- **Media3 一律译作 AVPlayer**：不要把 Android 的 `Media3PlayerActivity` 直接搬过来，
  鸿蒙侧用 `AVPlayerPage` + `XComponent` + `@kit.MediaKit`。
- **控件走 ArkUIWidgets**：新页面优先复用现有 HAR，不要在 App 里复制粘贴控件；
  缺少的控件在 `ArkUIWidgets/` 新增 HAR，并在其 README 更新清单。
- **接口从模块的 `Index.ets` 导出**：HAR 内部的 `src/main/ets` 不直接被宿主引用，
  统一通过包名 `@caojun/xxx` 导入。
- **网页脚本集中在 `PageInjector.ets`**：站点改版时只改选择器，不要在页面里散落注入脚本。
- **JS 桥接名保持 `AndroidBridge`**：为与 Android 版脚本 100% 复用，鸿蒙的 `javaScriptProxy`
  仍注册为 `AndroidBridge`，方法名不变（`onNav` / `onLines` / `onPageMeta` / `onProgress` / `onPlayClick`）。
- **网络与权限**：HAR 的 `module.json5` 自行声明 `INTERNET`、`GET_NETWORK_INFO`，
  构建时合并到 App；新增权限时同步更新对应 README。
- **本仓库没有提交签名证书**：`*.p12` / `*.cer` / `*.p7b` 已在 `.gitignore` 中忽略，
  使用 DevEco Studio 的自动签名或个人证书。

## 相关文档

- [WebFilm/README.md](WebFilm/README.md) — 网页壳的功能、站点适配与构建方式
- [ArkUIWidgets/README.md](ArkUIWidgets/README.md) — 独立 ArkUI 控件工程与配色约定
- [MovieDb/README.md](MovieDb/README.md) — 系列电影识别与 TMDb 接入
- [PlayerKit/README.md](PlayerKit/README.md) — AVPlayer、默认播放器、观看历史与离线缓存
