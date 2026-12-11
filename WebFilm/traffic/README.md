# traffic

可复用的流量统计 HAR 模块（对应 Android 的 `WebFilm/traffic`）。

## 对外 API

包名：`@caojun/traffic`

- `TrafficStore`：读取 uid 累计流量、按天增量记录、汇总今日 / 本周 / 本月、当前网络类型；
- `TrafficPanel`：默认界面（汇总卡片 + 本月每日列表），跟随宿主的 `WidgetTheme` 配色；
- `TrafficUsage` / `TrafficDay` / `formatBytes()`：数据模型与格式化。

```ts
import { TrafficPanel, TrafficStore } from '@caojun/traffic';

// 只要界面
TrafficPanel()

// 只要数据
const store = new TrafficStore(context);
const usage = await store.refresh();
```

## 实现说明

- 鸿蒙没有 Android `NetworkStatsManager` 那种按天查询历史 bucket 的系统 API，
  `TrafficStore` 读取 `@kit.NetworkKit` 的 `statistics.getUidRxBytes / getUidTxBytes`，
  在每次刷新时把相对上次的增量写进当天的记录；
- 每天一条记录，最多保留 92 天，存 `@ohos.data.preferences`（文件名 `traffic_stats`）；
- 当前网络用 `connection.getDefaultNetSync()` + `getNetCapabilitiesSync()` 判断
  WiFi / 移动数据 / 有线 / 无网络；
- 系统累计值变小（例如重装）时按重置处理，从 0 重新累计。

## 限制

- 第一次安装前的历史流量无法补录；App 未运行期间不会产生每日记录；
- 部分设备或权限受限的环境下 `statistics` 可能返回 0 或抛异常，此时只显示 0（已做容错）；
- 4G / 5G 无法拆分，只显示「移动数据」；
- 统计的是本应用 uid 的流量，不含其他应用。

## 依赖

```json5
"dependencies": {
  "@caojun/widgets-theme": "file:../../ArkUIWidgets/theme"
}
```

`module.json5` 声明了 `ohos.permission.INTERNET`、`ohos.permission.GET_NETWORK_INFO`，
构建时合并到主 App。
