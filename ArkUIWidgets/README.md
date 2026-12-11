# ArkUIWidgets

工作区级的 ArkUI 控件库（对应 Android 的 `ComposeWidgets`）：**一个控件一个 HAR 模块**，配色集中维护。
所有鸿蒙工程的通用控件都应放在这里复用，不要在业务工程里重复实现。

## 控件清单

| 模块（目录） | 包名 | 主要 API | 能力 | 使用方 |
|---|---|---|---|---|
| `theme/` | `@caojun/widgets-theme` | `WidgetKeys`、`WidgetColors`、`applyTheme()`、`blend()`、`luminance()`、`DEFAULT_ACCENT` | 控件公共配色；写入 `AppStorage`，控件用 `@StorageProp` 读取；默认从强调色推导 | WebFilm、PlayerKit、traffic |
| `segmented/common/` | `@caojun/widgets-segmented-common` | `SegmentedOption { key, label }` | 两个分段控件共用的选项模型 | 内部使用 |
| `segmented/widgettheme/` | `@caojun/widgets-segmented-widgettheme` | `SegmentedControl` | 胶囊分段选择器：选中项主色填充、宽度均分；支持 `onLongSelected`（长按 AVPlayer 打开设置） | WebFilm、PlayerKit |
| `bottom-nav/` | `@caojun/widgets-bottom-nav` | `BottomNavBar`、`BottomNavItem`、`BottomNavDefaults.ContentHeight` | 图标 + 文字底部导航；选中胶囊指示器；背景可传半透明 alpha；默认高 64vp | WebFilm |
| `multi-progress/` | `@caojun/widgets-multi-progress` | `MultiProgressBar`、`ProgressLayer` | 任意层数叠加的进度条；底层轨道 + N 层进度，颜色由调用方传入 | PlayerKit |

新增控件后请同步更新上表。

## 在宿主工程中复用

鸿蒙的 HAR 通过 `build-profile.json5` 的 `srcPath` 挂载，通过 `oh-package.json5` 的 `file:` 依赖引入。

`WebFilm/build-profile.json5`（按需挂载，未用到的模块不要加）：

```json5
"modules": [
  { "name": "widgets_theme", "srcPath": "../ArkUIWidgets/theme" },
  { "name": "widgets_segmented_common", "srcPath": "../ArkUIWidgets/segmented/common" },
  { "name": "widgets_segmented_widgettheme", "srcPath": "../ArkUIWidgets/segmented/widgettheme" },
  { "name": "widgets_bottom_nav", "srcPath": "../ArkUIWidgets/bottom-nav" },
  { "name": "widgets_multi_progress", "srcPath": "../ArkUIWidgets/multi-progress" }
]
```

宿主的 `entry/oh-package.json5`：

```json5
"dependencies": {
  "@caojun/widgets-theme": "file:../../ArkUIWidgets/theme",
  "@caojun/widgets-segmented-widgettheme": "file:../../ArkUIWidgets/segmented/widgettheme",
  "@caojun/widgets-bottom-nav": "file:../../ArkUIWidgets/bottom-nav",
  "@caojun/widgets-multi-progress": "file:../../ArkUIWidgets/multi-progress"
}
```

宿主启动时把强调色写进 `AppStorage`，所有控件就共用同一套配色：

```ts
import { applyTheme } from '@caojun/widgets-theme';

applyTheme('#FF7A45');
```

## 配色

`applyTheme(accent)` 会写入以下 `AppStorage` 键（`WidgetKeys`）：

| 键 | 含义 | 默认值 / 推导 |
|---|---|---|
| `widget.accent` | 强调色 | 传入值 |
| `widget.onAccent` | 强调色上的文字 | 亮度 > 0.55 用深色，否则白色 |
| `widget.container` | 控件容器 | 强调色 28% 叠在 `#16161C` 上 |
| `widget.onContainer` | 容器上的文字 | 强调色 |
| `widget.muted` | 弱化色 | `#3A3A44` |
| `widget.bar` | 半透明栏底 | `#16161C` 82% 叠在 `#0E0E12` 上 |
| `widget.barSelected` / `widget.barUnselected` / `widget.barIndicator` | 底栏选中 / 未选中 / 指示器 | 强调色 / `#A9ADB8` / `#23232B` |
| `app.background` / `app.surface` / `app.surfaceVariant` / `app.onBackground` / `app.onSurfaceVariant` / `app.outline` / `app.error` | App 深色底 | `#0E0E12` / `#16161C` / `#23232B` / `#E8E8EE` / `#A9ADB8` / `#3A3A44` / `#FF6B6B` |

**控件只读 `AppStorage`，不单独写业务颜色。** 需要自定义颜色时通过组件参数传入。

## SegmentedControl

```ts
SegmentedControl({
  options: [
    { key: 'web', label: 'App 内' },
    { key: 'avplayer', label: 'AVPlayer' },
    { key: 'external', label: '外部播放器' }
  ],
  selected: this.defaultPlayer,
  onSelected: (key: string) => { this.defaultPlayer = key; },
  onLongSelected: (key: string) => {
    if (key === 'avplayer') { this.showAvSettings = true; }
  }
})
```

- `options` 用 `SegmentedOption`，`key` 回传、`label` 显示；
- 选中项主色填充，宽度均分；
- `onLongSelected` 用于长按「AVPlayer」打开播放器设置。

## BottomNavBar

```ts
BottomNavBar({
  items: [
    { key: '/index.html', label: '首页', icon: $r('app.media.ic_home') },
    { key: 'mine', label: '我的', icon: $r('app.media.ic_person') }
  ],
  selected: this.selectedTab,
  containerAlpha: 0.82,
  onSelected: (key: string) => this.chooseTab(key)
})
```

- 图标 + 文字，选中项有胶囊指示器；
- `icon` 由宿主传入自己的资源，控件库不绑定业务图标；
- `containerAlpha` 为 0～1，配合页面延伸到底部栏后面；
- 底部安全区由宿主处理（`WebFilm` 在页面注入 `body padding-bottom`）。

## MultiProgressBar

```ts
MultiProgressBar({
  layers: [
    { fraction: downloadProgress, color: '#3A3A44' },
    { fraction: watchProgress, color: this.accent }
  ],
  trackColor: '#23232B',
  barHeight: 3
})
```

- 底层固定是 `trackColor`，表示总长度；
- `layers` 按顺序叠加，后面的层画在上面；
- 支持任意层数，不只是两种进度；
- 每层 `fraction` 自动限制在 0..1；
- 颜色全部由调用方传入，控件本身不硬编码。

观看历史里的用法：浅色层是下载进度，实色层是观看进度。

## 新增控件

1. 在 `ArkUIWidgets/` 下新建同级目录（目录名即模块名，如 `switch/` ↔ `@caojun/widgets-switch`）。
2. 复制现有模块的 `build-profile.json5`、`hvigorfile.ts`、`oh-package.json5`、`src/main/module.json5`。
3. `module.json5` 里 `"type": "har"`，`"name"` 用下划线命名（如 `widgets_switch`）。
4. `Index.ets` 只导出公开 API，内部文件放在 `src/main/ets/`。
5. 在 `ArkUIWidgets/build-profile.json5` 注册模块。
6. 颜色一律取自 `AppStorage`（`WidgetKeys`），尺寸/动画参数通过组件参数暴露。
7. 更新本 README 的「控件清单」和对应的用法小节。
8. 通知使用方（当前为 WebFilm、PlayerKit）：在宿主 `build-profile.json5` 与
   `oh-package.json5` 里加上新模块即可使用。

## 构建

```powershell
cd ArkUIWidgets
hvigorw.bat --mode module -p module=widgets_theme@default assembleHar
```

单独构建 HAR 一般不需要，直接在宿主工程里编译即可（DevEco Studio 会一起构建）。
