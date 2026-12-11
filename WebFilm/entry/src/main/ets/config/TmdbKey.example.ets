// TMDb API Key 只使用 https://www.themoviedb.org/settings/api 页面中的
// 「API 密钥（API Key）」字段（v3 auth，32 位十六进制），
// 不要使用「API 读访问令牌（API Read Access Token）」，那是 v4 Bearer Token。
//
// 写入用户环境变量（任选其一，设置后需重启 DevEco Studio / 终端）：
//   PowerShell:
//     [Environment]::SetEnvironmentVariable('TMDB_API_KEY', '你的API密钥', 'User')
//   CMD:
//     setx TMDB_API_KEY "你的API密钥"
//
// 正常情况下不需要手动创建本文件：
// hvigorfile.ts 会在构建时根据环境变量生成真正的 TmdbKey.ets（已 gitignore）。
// 只有在无法使用环境变量时，才复制本文件为 TmdbKey.ets 并手动填写。
export const TMDB_API_KEY: string = '';
