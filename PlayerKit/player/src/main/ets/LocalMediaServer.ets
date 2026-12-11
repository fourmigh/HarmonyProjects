import { socket } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { PlayerVideoCache } from './PlayerVideoCache';

interface RangeInfo {
  start: number;
  end: number;
}

/**
 * 本地媒体服务：把 filesDir/avplayer/<key>/ 下的 index.m3u8 和分片
 * 通过 http://127.0.0.1:<port>/<key>/... 提供给 AVPlayer。
 *
 * AVPlayer 的 url 只接受 http(s):// 或 fd://，不能直接播放 file:// m3u8；
 * 用本地 HTTP 服务即可实现「下载到本地再播放」。
 */
export class LocalMediaServer {
  private static shared: LocalMediaServer | null = null;

  static get(context: common.Context): LocalMediaServer {
    if (LocalMediaServer.shared === null) {
      LocalMediaServer.shared = new LocalMediaServer(context);
    }
    return LocalMediaServer.shared;
  }

  private context: common.Context;
  private server: socket.TCPSocketServer | null = null;
  private port: number = 0;
  private starting: Promise<string> | null = null;

  constructor(context: common.Context) {
    this.context = context;
  }

  /** 启动服务并返回基础地址（只启动一次）。 */
  async baseUrl(): Promise<string> {
    if (this.port > 0) {
      return `http://127.0.0.1:${this.port}`;
    }
    if (this.starting !== null) {
      return this.starting;
    }
    this.starting = this.start();
    return this.starting;
  }

  private async start(): Promise<string> {
    const server: socket.TCPSocketServer = socket.constructTCPSocketServerInstance();
    let bound: number = 0;
    for (let port = 18080; port < 18090; port++) {
      try {
        await server.listen({ address: '127.0.0.1', port: port, family: 1 });
        bound = port;
        break;
      } catch (e) {
        // 端口被占用，试下一个
      }
    }
    if (bound === 0) {
      throw new Error('local media server: no free port');
    }
    this.server = server;
    this.port = bound;
    server.on('connect', (connection: socket.TCPSocketConnection) => {
      this.handleConnection(connection);
    });
    return `http://127.0.0.1:${bound}`;
  }

  private handleConnection(connection: socket.TCPSocketConnection): void {
    let request: string = '';
    connection.on('message', (info: socket.SocketMessageInfo) => {
      try {
        const bytes: Uint8Array = new Uint8Array(info.message);
        for (let i = 0; i < bytes.length; i++) {
          request += String.fromCharCode(bytes[i]);
        }
      } catch (e) {
        return;
      }
      if (request.indexOf('\r\n\r\n') >= 0) {
        const value: string = request;
        request = '';
        this.respond(connection, value);
      }
    });
  }

  private async respond(connection: socket.TCPSocketConnection, request: string): Promise<void> {
    try {
      const lines: string[] = request.split('\r\n');
      if (lines.length === 0) {
        await connection.close();
        return;
      }
      const parts: string[] = lines[0].split(' ');
      if (parts.length < 2) {
        await connection.close();
        return;
      }
      let path: string = parts[1];
      const query: number = path.indexOf('?');
      if (query >= 0) {
        path = path.substring(0, query);
      }
      try {
        path = decodeURIComponent(path);
      } catch (e) {
        // 保留原 path
      }
      const segments: string[] = path.split('/').filter((item: string) => item.length > 0);
      if (segments.length !== 2 || segments[0].indexOf('..') >= 0 ||
        segments[1].indexOf('..') >= 0) {
        await this.sendText(connection, 400, 'Bad Request', 'text/plain', 'bad path');
        return;
      }
      const filePath: string = `${PlayerVideoCache.root(this.context)}/${segments[0]}/${segments[1]}`;
      if (!fileIo.accessSync(filePath)) {
        const ready: boolean = await this.waitForFile(filePath, 30000);
        if (!ready) {
          await connection.close();
          return;
        }
      }
      const range: RangeInfo | null = this.parseRange(lines);
      await this.sendFile(connection, filePath, segments[1], range);
    } catch (e) {
      try {
        await connection.close();
      } catch (e2) {
        // ignore
      }
    }
  }

  private async waitForFile(path: string, timeoutMs: number): Promise<boolean> {
    const start: number = Date.now();
    while (!fileIo.accessSync(path)) {
      if (Date.now() - start > timeoutMs) {
        return false;
      }
      await new Promise<void>((resolve: () => void) => {
        setTimeout(() => resolve(), 300);
      });
    }
    return true;
  }

  private parseRange(lines: string[]): RangeInfo | null {
    for (let i = 0; i < lines.length; i++) {
      const match: RegExpExecArray | null = /^Range:\s*bytes=(\d+)-(\d*)/i.exec(lines[i].trim());
      if (match) {
        const start: number = parseInt(match[1], 10);
        const endText: string = match[2];
        return { start: start, end: endText.length > 0 ? parseInt(endText, 10) : -1 };
      }
    }
    return null;
  }

  private contentType(name: string): string {
    if (name.endsWith('.m3u8')) {
      return 'application/vnd.apple.mpegurl';
    }
    if (name.endsWith('.ts')) {
      return 'video/mp2t';
    }
    if (name.endsWith('.m4s') || name.endsWith('.mp4')) {
      return 'video/mp4';
    }
    if (name.endsWith('.key')) {
      return 'application/octet-stream';
    }
    return 'application/octet-stream';
  }

  private async sendFile(
    connection: socket.TCPSocketConnection,
    path: string,
    name: string,
    range: RangeInfo | null
  ): Promise<void> {
    const stat: fileIo.Stat = fileIo.statSync(path);
    const size: number = stat.size;
    let start: number = 0;
    let end: number = size - 1;
    let partial: boolean = false;
    if (range !== null) {
      start = range.start < 0 ? 0 : range.start;
      end = range.end >= 0 && range.end < size ? range.end : size - 1;
      if (start > end || start >= size) {
        await this.sendText(connection, 416, 'Range Not Satisfiable', 'text/plain', '');
        return;
      }
      partial = true;
    }
    const length: number = end - start + 1;
    const buffer: ArrayBuffer = new ArrayBuffer(length);
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      fileIo.readSync(file.fd, buffer, { offset: start, length: length });
    } finally {
      fileIo.closeSync(file);
    }

    const contentType: string = this.contentType(name);
    let header: string = partial
      ? `HTTP/1.1 206 Partial Content\r\n`
      : `HTTP/1.1 200 OK\r\n`;
    header += `Content-Type: ${contentType}\r\n`;
    header += `Content-Length: ${length}\r\n`;
    header += `Accept-Ranges: bytes\r\n`;
    if (partial) {
      header += `Content-Range: bytes ${start}-${end}/${size}\r\n`;
    }
    header += `Connection: close\r\n\r\n`;

    const headerBytes: Uint8Array = new Uint8Array(header.length);
    for (let i = 0; i < header.length; i++) {
      headerBytes[i] = header.charCodeAt(i);
    }
    const body: Uint8Array = new Uint8Array(buffer);
    const out: Uint8Array = new Uint8Array(headerBytes.length + body.length);
    out.set(headerBytes, 0);
    out.set(body, headerBytes.length);
    await connection.send({ data: out.buffer as ArrayBuffer });
    await connection.close();
  }

  private async sendText(
    connection: socket.TCPSocketConnection,
    code: number,
    reason: string,
    contentType: string,
    body: string
  ): Promise<void> {
    const header: string =
      `HTTP/1.1 ${code} ${reason}\r\nContent-Type: ${contentType}\r\n` +
        `Content-Length: ${body.length}\r\nConnection: close\r\n\r\n`;
    const bytes: Uint8Array = new Uint8Array(header.length + body.length);
    for (let i = 0; i < header.length; i++) {
      bytes[i] = header.charCodeAt(i);
    }
    for (let i = 0; i < body.length; i++) {
      bytes[header.length + i] = body.charCodeAt(i);
    }
    await connection.send({ data: bytes.buffer as ArrayBuffer });
    await connection.close();
  }
}
