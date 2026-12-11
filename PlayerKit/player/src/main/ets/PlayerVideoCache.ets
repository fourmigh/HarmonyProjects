import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';

/** 播放/下载共用缓存目录：filesDir/avplayer，不自动淘汰。 */
export class PlayerVideoCache {
  static readonly DIR_NAME: string = 'avplayer';

  static root(context: common.Context): string {
    return `${context.filesDir}/${PlayerVideoCache.DIR_NAME}`;
  }

  /** 用地址生成稳定的目录名，避免非法字符。 */
  static keyOf(url: string): string {
    let hash: number = 0x811c9dc5;
    for (let i = 0; i < url.length; i++) {
      hash = hash ^ url.charCodeAt(i);
      hash = (hash * 0x01000193) >>> 0;
    }
    return `v${hash.toString(16)}_${url.length}`;
  }

  static episodeDir(context: common.Context, url: string): string {
    return `${PlayerVideoCache.root(context)}/${PlayerVideoCache.keyOf(url)}`;
  }

  static ensureDir(path: string): void {
    try {
      if (!fileIo.accessSync(path)) {
        fileIo.mkdirSync(path, true);
      }
    } catch (e) {
      // 目录已存在或无权限
    }
  }

  /** 下载完成的标记文件：任务重启后仍能判断本地是否完整。 */
  static isComplete(context: common.Context, url: string): boolean {
    const path: string = `${PlayerVideoCache.episodeDir(context, url)}/.complete`;
    try {
      return fileIo.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  static markComplete(context: common.Context, url: string): void {
    const dir: string = PlayerVideoCache.episodeDir(context, url);
    PlayerVideoCache.ensureDir(dir);
    try {
      const file = fileIo.openSync(`${dir}/.complete`,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, '1');
      fileIo.closeSync(file);
    } catch (e) {
      // 标记失败不影响播放
    }
  }

  /** 本地重写后的 m3u8；至少有一个分片时才返回，避免空播放列表导致黑屏。 */
  static localPlaylist(context: common.Context, url: string): string {
    const dir: string = PlayerVideoCache.episodeDir(context, url);
    const path: string = `${dir}/index.m3u8`;
    try {
      if (!fileIo.accessSync(path)) {
        return '';
      }
      if (!fileIo.accessSync(`${dir}/seg_0.ts`) && !fileIo.accessSync(`${dir}/seg_0.m4s`)) {
        return '';
      }
      return path;
    } catch (e) {
      return '';
    }
  }

  /** 递归统计目录大小（字节）。 */
  static sizeOf(path: string): number {
    let total: number = 0;
    try {
      if (!fileIo.accessSync(path)) {
        return 0;
      }
      const names: string[] = fileIo.listFileSync(path);
      for (let i = 0; i < names.length; i++) {
        const child: string = `${path}/${names[i]}`;
        const stat: fileIo.Stat = fileIo.statSync(child);
        if (stat.isDirectory()) {
          total += PlayerVideoCache.sizeOf(child);
        } else {
          total += stat.size;
        }
      }
    } catch (e) {
      return total;
    }
    return total;
  }

  static size(context: common.Context): number {
    return PlayerVideoCache.sizeOf(PlayerVideoCache.root(context));
  }

  static clear(context: common.Context): void {
    const path: string = PlayerVideoCache.root(context);
    try {
      if (fileIo.accessSync(path)) {
        fileIo.rmdirSync(path);
      }
    } catch (e) {
      // 忽略清理失败
    }
  }
}
