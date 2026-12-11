# MovieDb

系列电影元数据模块（对应 Android 的 `MovieDb`）。给定一部电影的中文标题，判断它属于哪个系列，
并列出系列里的所有电影。

## 模块

| 模块 | 包名 | 说明 |
|---|---|---|
| `series/` | `@caojun/series` | TMDb 查询、标题清洗、本地缓存 |

对外只暴露：

```ts
import { SeriesResolver, Series } from '@caojun/series';

const resolver = new SeriesResolver(context, BuildProfile.TMDB_API_KEY);

const series: Series | null = await resolver.resolve('疾速追杀');
```

```ts
interface Series {
  tmdbId: number;
  name: string;
  movies: SeriesMovie[];
}

interface SeriesMovie {
  tmdbId: number;
  title: string;
  originalTitle: string;
  year: string;
}
```

`resolve` 返回 `null` 表示「不是系列电影」或「查不到」。

## 包结构

```
series/src/main/ets/
├── Models.ets          # Series / SeriesMovie
├── TmdbClient.ets      # TMDb：搜索、belongs_to_collection、合集详情（@kit.NetworkKit）
├── SeriesResolver.ets  # 标题清洗 + 缓存优先 + 调 TMDb
└── SeriesStore.ets     # preferences + JSON 缓存
```

## TMDb 访问

TMDb 官方域名 `api.themoviedb.org` 在国内经常连接超时；
本模块默认使用短域名：

```
https://api.tmdb.org
```

实测国内可直连。如果需要换镜像，改 `TmdbClient` 构造函数的 `baseUrl` 即可。

API key 不写进代码，由宿主传入。`WebFilm` 的接入方式：

```json5
// WebFilm/entry/build-profile.json5
"buildOption": {
  "arkOptions": {
    "buildProfileFields": {
      "TMDB_API_KEY": "你的API密钥"
    }
  }
}
```

```ts
import BuildProfile from 'BuildProfile';
new SeriesResolver(context, BuildProfile.TMDB_API_KEY);
```

申请地址：<https://www.themoviedb.org/settings/api>

## 标题清洗

站点标题经常带「HD 中字」「4K」「[电影解说]」等噪声，查询前会：

- 去掉括号内容（中英文括号）；
- 去掉画质、语言、解说、预告等后缀；
- 合并空白。

清洗后的标题同时作为缓存 key。

## 缓存

- 使用 `@ohos.data.preferences`（文件名 `movie_series`）+ JSON；
- 以清洗后的标题为 key，缓存整个 `Series`；
- 查不到的结果不缓存，下次会重新请求。

## 构建

```powershell
cd MovieDb
hvigorw.bat --mode module -p module=series@default assembleHar
```

宿主通过 `build-profile.json5` 的 `srcPath` + `oh-package.json5` 的 `file:` 引用：

```json5
// WebFilm/build-profile.json5
{ "name": "series", "srcPath": "../MovieDb/series" }

// WebFilm/entry/oh-package.json5
"@caojun/series": "file:../../MovieDb/series"
```

## 限制

- 只支持电影（`/search/movie`），电视剧 / 综艺不参与系列识别；
- 依赖 TMDb 数据，冷门片、别名、台译名可能查不到；
- 站点标题与 TMDb 标题差异过大时需要人工修正匹配规则；
- 鸿蒙端网络请求使用 `@kit.NetworkKit` 的 `http`，需要 `ohos.permission.INTERNET`
  （已在 `series/src/main/module.json5` 声明，构建时合并到 App）。
