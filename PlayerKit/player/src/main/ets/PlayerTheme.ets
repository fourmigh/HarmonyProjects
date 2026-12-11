/** 播放器配色：强调色由设置里的主题颜色驱动，App 与播放器共用。 */
export class PlayerTheme {
  static readonly BG: string = '#000000';
  static readonly TEXT: string = '#FFFFFF';
  static readonly TEXT_SECONDARY: string = '#B9BCC8';
  static readonly PANEL: string = '#1A1A20';
  static readonly TRACK: string = '#3A3A44';

  /** 强调色（进度条、缓冲圈、控制按钮）。 */
  static accent: string = '#FF7A45';
}
