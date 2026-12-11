import { appTasks } from '@ohos/hvigor-ohos-plugin';
import * as fs from 'fs';
import * as path from 'path';

/**
 * 从环境变量 TMDB_API_KEY 生成 entry/src/main/ets/config/TmdbKey.ets。
 *
 * TMDb API Key 只使用 https://www.themoviedb.org/settings/api 页面中的
 * 「API 密钥（API Key）」字段（v3 auth，32 位十六进制）。
 * 不要使用「API 读访问令牌（API Read Access Token）」，那是 v4 Bearer Token，
 * 本工程通过 ?api_key=... 请求。
 *
 * 写入用户环境变量（任选其一，设置后需重启 DevEco Studio / 终端）：
 *   PowerShell:
 *     [Environment]::SetEnvironmentVariable('TMDB_API_KEY', '你的API密钥', 'User')
 *   CMD:
 *     setx TMDB_API_KEY "你的API密钥"
 *
 * 这样 Android（Gradle）和鸿蒙（hvigor）都只读同一个环境变量，
 * 不需要在仓库里保存密钥。生成的文件已在 .gitignore 中忽略。
 */
function generateTmdbKey(): void {
  try {
    const key: string = process.env.TMDB_API_KEY ?? '';
    const dir: string = path.join(process.cwd(), 'entry', 'src', 'main', 'ets', 'config');
    const target: string = path.join(dir, 'TmdbKey.ets');
    const escaped: string = key.replace(/\\/g, '\\\\').replace(/'/g, '\\\'');
    const content: string =
      '// 由 hvigorfile.ts 根据环境变量 TMDB_API_KEY 生成，请勿提交。\n' +
      `export const TMDB_API_KEY: string = '${escaped}';\n`;

    fs.mkdirSync(dir, { recursive: true });
    let current: string = '';
    if (fs.existsSync(target)) {
      current = fs.readFileSync(target, 'utf8');
    }
    if (current !== content) {
      fs.writeFileSync(target, content, 'utf8');
    }
  } catch (e) {
    // 生成失败不阻塞构建；代码会退化为空 key，系列电影识别不可用
  }
}

generateTmdbKey();

export default {
  system: appTasks,
  plugins: []
}
