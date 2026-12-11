/**
 * 工作区级 ArkUI 控件配色。
 *
 * ArkUI 没有 CompositionLocal，统一用 AppStorage 传递颜色：
 * 宿主在启动时调用 [applyTheme]（强调色变化时再调一次），
 * 控件用 `@StorageProp('widget.accent') accent: string = DEFAULT_ACCENT` 读取。
 */

export const DEFAULT_ACCENT: string = '#FF7A45';

export class WidgetKeys {
  static readonly accent: string = 'widget.accent';
  static readonly onAccent: string = 'widget.onAccent';
  static readonly container: string = 'widget.container';
  static readonly onContainer: string = 'widget.onContainer';
  static readonly muted: string = 'widget.muted';
  static readonly bar: string = 'widget.bar';
  static readonly barSelected: string = 'widget.barSelected';
  static readonly barUnselected: string = 'widget.barUnselected';
  static readonly barIndicator: string = 'widget.barIndicator';

  static readonly background: string = 'app.background';
  static readonly surface: string = 'app.surface';
  static readonly onBackground: string = 'app.onBackground';
  static readonly surfaceVariant: string = 'app.surfaceVariant';
  static readonly onSurfaceVariant: string = 'app.onSurfaceVariant';
  static readonly outline: string = 'app.outline';
  static readonly error: string = 'app.error';
}

/** 控件公共配色（与 Android 版 WidgetColors 字段一一对应）。 */
export interface WidgetColors {
  accent: string;
  onAccent: string;
  container: string;
  onContainer: string;
  muted: string;
  bar: string;
  barSelected: string;
  barUnselected: string;
  barIndicator: string;
}

const DARK_BACKGROUND: string = '#0E0E12';
const DARK_SURFACE: string = '#16161C';
const DARK_SURFACE_VARIANT: string = '#23232B';
const DARK_ON_SURFACE: string = '#E8E8EE';

function clamp255(v: number): number {
  if (v < 0) {
    return 0;
  }
  if (v > 255) {
    return 255;
  }
  return Math.round(v);
}

/** '#RRGGBB' / '#AARRGGBB' -> [r,g,b,a] */
export function parseColor(hex: string): number[] {
  let value: string = hex.trim();
  if (value.startsWith('#')) {
    value = value.substring(1);
  }
  if (value.length === 3) {
    value = `${value[0]}${value[0]}${value[1]}${value[1]}${value[2]}${value[2]}`;
  }
  let a: number = 255;
  if (value.length === 8) {
    a = parseInt(value.substring(0, 2), 16);
    value = value.substring(2);
  }
  if (value.length !== 6) {
    return [14, 14, 18, 255];
  }
  return [
    parseInt(value.substring(0, 2), 16),
    parseInt(value.substring(2, 4), 16),
    parseInt(value.substring(4, 6), 16),
    a
  ];
}

function toHex2(v: number): string {
  const s: string = clamp255(v).toString(16);
  return s.length < 2 ? `0${s}` : s;
}

export function toHex(r: number, g: number, b: number): string {
  return `#${toHex2(r)}${toHex2(g)}${toHex2(b)}`.toUpperCase();
}

/** src 以 alpha 叠在 dst 上。 */
export function blend(src: string, alpha: number, dst: string): string {
  const s: number[] = parseColor(src);
  const d: number[] = parseColor(dst);
  const k: number = alpha < 0 ? 0 : (alpha > 1 ? 1 : alpha);
  return toHex(
    s[0] * k + d[0] * (1 - k),
    s[1] * k + d[1] * (1 - k),
    s[2] * k + d[2] * (1 - k)
  );
}

/** 相对亮度，用于决定强调色上的文字用黑还是白。 */
export function luminance(hex: string): number {
  const c: number[] = parseColor(hex);
  return (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]) / 255;
}

/** 生成一套控件配色。 */
export function widgetColorsFrom(accent: string): WidgetColors {
  return {
    accent: accent,
    onAccent: luminance(accent) > 0.55 ? '#241009' : '#FFFFFF',
    container: blend(accent, 0.28, DARK_SURFACE),
    onContainer: accent,
    muted: '#3A3A44',
    bar: blend('#16161C', 0.82, DARK_BACKGROUND),
    barSelected: accent,
    barUnselected: '#A9ADB8',
    barIndicator: DARK_SURFACE_VARIANT
  };
}

/** 强调色变化时调用；同时写入宿主 App 的深色底。 */
export function applyTheme(accent: string): void {
  const colors: WidgetColors = widgetColorsFrom(accent);
  AppStorage.setOrCreate(WidgetKeys.accent, colors.accent);
  AppStorage.setOrCreate(WidgetKeys.onAccent, colors.onAccent);
  AppStorage.setOrCreate(WidgetKeys.container, colors.container);
  AppStorage.setOrCreate(WidgetKeys.onContainer, colors.onContainer);
  AppStorage.setOrCreate(WidgetKeys.muted, colors.muted);
  AppStorage.setOrCreate(WidgetKeys.bar, colors.bar);
  AppStorage.setOrCreate(WidgetKeys.barSelected, colors.barSelected);
  AppStorage.setOrCreate(WidgetKeys.barUnselected, colors.barUnselected);
  AppStorage.setOrCreate(WidgetKeys.barIndicator, colors.barIndicator);

  AppStorage.setOrCreate(WidgetKeys.background, DARK_BACKGROUND);
  AppStorage.setOrCreate(WidgetKeys.surface, DARK_SURFACE);
  AppStorage.setOrCreate(WidgetKeys.onBackground, DARK_ON_SURFACE);
  AppStorage.setOrCreate(WidgetKeys.surfaceVariant, DARK_SURFACE_VARIANT);
  AppStorage.setOrCreate(WidgetKeys.onSurfaceVariant, '#A9ADB8');
  AppStorage.setOrCreate(WidgetKeys.outline, '#3A3A44');
  AppStorage.setOrCreate(WidgetKeys.error, '#FF6B6B');
}
