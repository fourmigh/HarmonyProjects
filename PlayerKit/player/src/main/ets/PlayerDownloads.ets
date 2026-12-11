import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { PlayerVideoCache } from './PlayerVideoCache';

/** 下载任务状态。 */
export class DownloadState {
  static readonly QUEUED: string = 'queued';
  static readonly DOWNLOADING: string = 'downloading';
  static readonly PAUSED: string = 'paused';
  static readonly COMPLETED: string = 'completed';
  static readonly FAILED: string = 'failed';
}

export interface DownloadTask {
  url: string;
  title: string;
  episode: string;
  dir: string;
  state: string;
  doneSegments: number;
  totalSegments: number;
  error: string;
}

interface SegmentPlan {
  info: string;
  url: string;
  local: string;
  done: boolean;
}

interface PlaylistPlan {
  header: string[];
  segments: SegmentPlan[];
  keyLine: string;
}

const UA: string =
  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

function absoluteUrl(base: string, path: string): string {
  if (/^https?:\/\//i.test(path)) {
    return path;
  }
  if (path.startsWith('//')) {
    const protocol: string = base.startsWith('https://') ? 'https:' : 'http:';
    return `${protocol}${path}`;
  }
  if (path.startsWith('/')) {
    const host: RegExpExecArray | null = /^https?:\/\/[^/]+/i.exec(base);
    return host ? `${host[0]}${path}` : path;
  }
  const index: number = base.lastIndexOf('/');
  return index >= 0 ? `${base.substring(0, index + 1)}${path}` : path;
}

/**
 * HLS 分片下载器：替代 Android 的 Media3 DownloadManager。
 * 解析 m3u8、下载 ts/m4s 分片与密钥，重写成只包含已下载分片的本地 index.m3u8。
 */
export class PlayerDownloads {
  private static shared: PlayerDownloads | null = null;

  static get(context: common.Context): PlayerDownloads {
    if (PlayerDownloads.shared === null) {
      PlayerDownloads.shared = new PlayerDownloads(context);
    }
    return PlayerDownloads.shared;
  }

  private context: common.Context;
  private tasks: Record<string, DownloadTask> = {};
  private paused: Record<string, boolean> = {};
  private queue: string[] = [];
  private active: string = '';
  private focusPaused: string[] = [];
  private focusedUrl: string = '';
  private running: boolean = false;
  private listener: (() => void) | null = null;

  constructor(context: common.Context) {
    this.context = context;
  }

  setListener(listener: () => void): void {
    this.listener = listener;
  }

  private notify(): void {
    if (this.listener) {
      this.listener();
    }
  }

  taskOf(url: string): DownloadTask | null {
    const task: DownloadTask | undefined = this.tasks[url];
    return task ? task : null;
  }

  progressOf(url: string): number {
    const task: DownloadTask | undefined = this.tasks[url];
    if (!task) {
      return PlayerVideoCache.isComplete(this.context, url) ? 1 : 0;
    }
    if (task.state === DownloadState.COMPLETED) {
      return 1;
    }
    if (task.totalSegments <= 0) {
      return 0;
    }
    return task.doneSegments / task.totalSegments;
  }

  isCompleted(url: string): boolean {
    const task: DownloadTask | undefined = this.tasks[url];
    return (!!task && task.state === DownloadState.COMPLETED) ||
      PlayerVideoCache.isComplete(this.context, url);
  }

  list(): DownloadTask[] {
    const result: DownloadTask[] = [];
    const keys: string[] = Object.keys(this.tasks);
    for (let i = 0; i < keys.length; i++) {
      result.push(this.tasks[keys[i]]);
    }
    return result;
  }

  /** 创建任务（已存在则复用），放进队列。 */
  enqueue(url: string, title: string, episode: string, referer: string = ''): void {
    if (url.length === 0) {
      return;
    }
    if (this.tasks[url]) {
      return;
    }
    if (PlayerVideoCache.isComplete(this.context, url)) {
      // 上次已经下载完成，重启后直接恢复为已完成状态
      this.tasks[url] = {
        url: url,
        title: title,
        episode: episode,
        dir: PlayerVideoCache.episodeDir(this.context, url),
        state: DownloadState.COMPLETED,
        doneSegments: 1,
        totalSegments: 1,
        error: ''
      };
      this.notify();
      return;
    }
    const task: DownloadTask = {
      url: url,
      title: title,
      episode: episode,
      dir: PlayerVideoCache.episodeDir(this.context, url),
      state: DownloadState.QUEUED,
      doneSegments: 0,
      totalSegments: 0,
      error: ''
    };
    this.tasks[url] = task;
    this.queue.push(url);
    this.notify();
    this.schedule(referer);
  }

  /** 当前播放的集插队，其他下载暂时暂停；当前集完成后恢复。 */
  focus(url: string, referer: string = ''): void {
    const task: DownloadTask | undefined = this.tasks[url];
    if (!task || task.state === DownloadState.COMPLETED) {
      return;
    }
    const keys: string[] = Object.keys(this.tasks);
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      if (key !== url && this.tasks[key].state === DownloadState.QUEUED) {
        this.tasks[key].state = DownloadState.PAUSED;
        this.paused[key] = true;
        this.focusPaused.push(key);
      }
    }
    this.queue = this.queue.filter((item: string) => item !== url);
    this.queue.unshift(url);
    this.focusedUrl = url;
    this.paused[url] = false;
    if (task.state === DownloadState.PAUSED || task.state === DownloadState.FAILED) {
      task.state = DownloadState.QUEUED;
      task.error = '';
    }
    this.notify();
    this.schedule(referer);
  }

  pause(url: string): void {
    const task: DownloadTask | undefined = this.tasks[url];
    if (!task) {
      return;
    }
    this.paused[url] = true;
    if (task.state !== DownloadState.COMPLETED) {
      task.state = DownloadState.PAUSED;
    }
    this.notify();
  }

  resume(url: string, referer: string = ''): void {
    const task: DownloadTask | undefined = this.tasks[url];
    if (!task || task.state === DownloadState.COMPLETED) {
      return;
    }
    this.paused[url] = false;
    task.state = DownloadState.QUEUED;
    task.error = '';
    if (this.queue.indexOf(url) < 0) {
      this.queue.push(url);
    }
    this.notify();
    this.schedule(referer);
  }

  remove(url: string): void {
    this.paused[url] = true;
    this.queue = this.queue.filter((item: string) => item !== url);
    const dir: string = PlayerVideoCache.episodeDir(this.context, url);
    try {
      if (fileIo.accessSync(dir)) {
        fileIo.rmdirSync(dir);
      }
    } catch (e) {
      // 忽略删除失败
    }
    const remaining: Record<string, DownloadTask> = {};
    const keys: string[] = Object.keys(this.tasks);
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] !== url) {
        remaining[keys[i]] = this.tasks[keys[i]];
      }
    }
    this.tasks = remaining;
    this.notify();
  }

  private schedule(referer: string): void {
    if (this.running) {
      return;
    }
    this.running = true;
    this.runQueue(referer).finally(() => {
      this.running = false;
    });
  }

  private async runQueue(referer: string): Promise<void> {
    while (this.queue.length > 0) {
      const url: string = this.queue.shift() as string;
      const task: DownloadTask | undefined = this.tasks[url];
      if (!task || this.paused[url] || task.state === DownloadState.COMPLETED) {
        continue;
      }
      this.active = url;
      await this.download(task, referer);
      this.active = '';
      if (task.state === DownloadState.COMPLETED && url === this.focusedUrl) {
        this.focusedUrl = '';
        this.resumeFocusPaused(referer);
      }
    }
  }

  private resumeFocusPaused(referer: string): void {
    const list: string[] = this.focusPaused;
    this.focusPaused = [];
    for (let i = 0; i < list.length; i++) {
      const key: string = list[i];
      if (this.tasks[key] && this.tasks[key].state === DownloadState.PAUSED) {
        this.tasks[key].state = DownloadState.QUEUED;
        this.paused[key] = false;
        this.queue.push(key);
      }
    }
    if (this.queue.length > 0 && !this.running) {
      this.schedule(referer);
    }
  }

  private async download(task: DownloadTask, referer: string): Promise<void> {
    task.state = DownloadState.DOWNLOADING;
    task.error = '';
    this.notify();
    try {
      PlayerVideoCache.ensureDir(task.dir);
      const plan: PlaylistPlan | null = await this.resolvePlaylist(task, referer);
      if (!plan) {
        task.state = DownloadState.FAILED;
        task.error = '无法解析播放列表';
        this.notify();
        return;
      }
      task.totalSegments = plan.segments.length;
      if (task.totalSegments === 0) {
        task.state = DownloadState.FAILED;
        task.error = '播放列表为空';
        this.notify();
        return;
      }
      this.writeFullPlaylist(task, plan);
      this.writePlaylist(task, plan, false);
      for (let i = 0; i < plan.segments.length; i++) {
        if (this.paused[task.url]) {
          task.state = DownloadState.PAUSED;
          this.notify();
          return;
        }
        const segment: SegmentPlan = plan.segments[i];
        const target: string = `${task.dir}/${segment.local}`;
        if (!fileIo.accessSync(target)) {
          const data: ArrayBuffer | null = await this.fetchBytes(segment.url, referer);
          if (!data) {
            task.state = DownloadState.FAILED;
            task.error = `分片 ${i + 1} 下载失败`;
            this.notify();
            return;
          }
          this.writeBytes(target, data);
        }
        segment.done = true;
        task.doneSegments = i + 1;
        this.writePlaylist(task, plan, false);
        this.notify();
      }
      this.writePlaylist(task, plan, true);
      task.state = DownloadState.COMPLETED;
      task.doneSegments = task.totalSegments;
      PlayerVideoCache.markComplete(this.context, task.url);
      this.notify();
    } catch (e) {
      task.state = DownloadState.FAILED;
      task.error = '下载异常';
      this.notify();
    }
  }

  private async resolvePlaylist(task: DownloadTask, referer: string): Promise<PlaylistPlan | null> {
    const originalUrl: string = task.url;
    let url: string = task.url;
    let text: string = await this.fetchText(url, referer);
    if (text.length === 0) {
      return null;
    }
    if (text.indexOf('#EXT-X-STREAM-INF') >= 0) {
      const lines: string[] = text.split('\n');
      let variant: string = '';
      for (let i = 0; i < lines.length; i++) {
        const line: string = lines[i].trim();
        if (line.length > 0 && !line.startsWith('#')) {
          variant = absoluteUrl(url, line);
          break;
        }
      }
      if (variant.length === 0) {
        return null;
      }
      text = await this.fetchText(variant, referer);
      url = variant;
      if (text.length === 0) {
        return null;
      }
    }

    const lines: string[] = text.split('\n');
    const header: string[] = [];
    const segments: SegmentPlan[] = [];
    let keyLine: string = '';
    let pendingInfo: string = '';
    let index: number = 0;
    let endIndex: number = -1;

    for (let i = 0; i < lines.length; i++) {
      const raw: string = lines[i].replace('\r', '').trim();
      if (raw.length === 0) {
        continue;
      }
      if (raw.startsWith('#EXT-X-ENDLIST')) {
        endIndex = segments.length;
        continue;
      }
      if (raw.startsWith('#EXT-X-KEY')) {
        const match: RegExpMatchArray | null = raw.match(/URI="([^"]+)"/);
        if (match && match.length > 1) {
          keyLine = await this.downloadKey(task.dir, url, match[1], referer);
        }
        continue;
      }
      if (raw.startsWith('#')) {
        if (segments.length === 0) {
          header.push(raw);
        } else if (raw.startsWith('#EXTINF')) {
          pendingInfo = raw;
        }
        continue;
      }
      // 分片地址
      const segmentUrl: string = absoluteUrl(url, raw);
      if (segments.length === 0) {
        // 去掉 header 里的加密行，改由 keyLine 统一写入
      }
      const ext: string = segmentUrl.indexOf('.m4s') >= 0 ? 'm4s' : 'ts';
      segments.push({
        info: pendingInfo.length > 0 ? pendingInfo : '#EXTINF:0,',
        url: segmentUrl,
        local: `seg_${index}.${ext}`,
        done: false
      });
      pendingInfo = '';
      index++;
    }

    const filteredHeader: string[] = [];
    for (let i = 0; i < header.length; i++) {
      if (!header[i].startsWith('#EXT-X-KEY')) {
        filteredHeader.push(header[i]);
      }
    }
    if (keyLine.length > 0) {
      filteredHeader.push(keyLine);
    }
    return { header: filteredHeader, segments: segments, keyLine: keyLine };
  }

  private async downloadKey(dir: string, base: string, uri: string, referer: string): Promise<string> {
    const keyUrl: string = absoluteUrl(base, uri);
    PlayerVideoCache.ensureDir(dir);
    const localName: string = 'key.bin';
    const target: string = `${dir}/${localName}`;
    if (!fileIo.accessSync(target)) {
      const data: ArrayBuffer | null = await this.fetchBytes(keyUrl, referer);
      if (data) {
        this.writeBytes(target, data);
      }
    }
    return `#EXT-X-KEY:METHOD=AES-128,URI="${localName}"`;
  }

  private writePlaylist(task: DownloadTask, plan: PlaylistPlan, complete: boolean): void {
    const lines: string[] = plan.header.slice();
    for (let i = 0; i < plan.segments.length; i++) {
      const segment: SegmentPlan = plan.segments[i];
      if (!segment.done) {
        break;
      }
      lines.push(segment.info);
      lines.push(segment.local);
    }
    if (complete) {
      lines.push('#EXT-X-ENDLIST');
    }
    this.writeText(`${task.dir}/index.m3u8`, lines.join('\n'));
  }

  /** 完整播放列表：列出所有分片，播放器请求未下载的分片时由本地服务等待。 */
  private writeFullPlaylist(task: DownloadTask, plan: PlaylistPlan): void {
    const lines: string[] = plan.header.slice();
    for (let i = 0; i < plan.segments.length; i++) {
      const segment: SegmentPlan = plan.segments[i];
      lines.push(segment.info);
      lines.push(segment.local);
    }
    lines.push('#EXT-X-ENDLIST');
    this.writeText(`${task.dir}/full.m3u8`, lines.join('\n'));
  }

  private writeBytes(path: string, data: ArrayBuffer): void {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, data);
    } finally {
      fileIo.closeSync(file);
    }
  }

  private writeText(path: string, text: string): void {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, text);
    } finally {
      fileIo.closeSync(file);
    }
  }

  private async fetchText(url: string, referer: string): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 8000,
        expectDataType: http.HttpDataType.STRING,
        header: this.headers(referer)
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return '';
      }
      return String(response.result);
    } catch (e) {
      return '';
    } finally {
      request.destroy();
    }
  }

  private async fetchBytes(url: string, referer: string): Promise<ArrayBuffer | null> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 20000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        header: this.headers(referer)
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return null;
      }
      return response.result as ArrayBuffer;
    } catch (e) {
      return null;
    } finally {
      request.destroy();
    }
  }

  private headers(referer: string): Record<string, string> {
    const header: Record<string, string> = {
      'User-Agent': UA
    };
    if (referer.length > 0) {
      header['Referer'] = referer;
    }
    return header;
  }
}
