/** 一条可交给外部播放器的视频线路。 */
export interface VideoLine {
  name: string;
  url: string;
  id: string;
  current: boolean;
}

/** 从网页导航解析出来的栏目，iconKey 用于映射本地图标。 */
export interface NavItem {
  label: string;
  path: string;
  iconKey: string;
}

/** 网页回传的页面信息。 */
export interface PageMeta {
  title: string;
  cover: string;
  episode: string;
}

/** 站点搜索候选影片。 */
export interface SiteCandidate {
  videoId: string;
  sid: string;
  title: string;
  quality: string;
  qualityRank: number;
  pageUrl: string;
}

/** 选源结果：candidate 是画质最高的候选；playable=false 时 videoUrl 为空。 */
export interface SitePick {
  candidate: SiteCandidate;
  videoUrl: string;
  playable: boolean;
}
