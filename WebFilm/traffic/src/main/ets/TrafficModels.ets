/** 一天的流量。 */
export interface TrafficDay {
  date: string;
  rx: number;
  tx: number;
}

/** 汇总结果。 */
export interface TrafficUsage {
  todayRx: number;
  todayTx: number;
  weekRx: number;
  weekTx: number;
  monthRx: number;
  monthTx: number;
  /** WiFi / 移动数据 / 无网络。 */
  network: string;
  /** 本月每日记录，按日期升序。 */
  days: TrafficDay[];
}

export function emptyUsage(): TrafficUsage {
  return {
    todayRx: 0,
    todayTx: 0,
    weekRx: 0,
    weekTx: 0,
    monthRx: 0,
    monthTx: 0,
    network: '未知',
    days: []
  };
}

/** 字节数格式化。 */
export function formatBytes(bytes: number): string {
  if (!isFinite(bytes) || bytes <= 0) {
    return '0 B';
  }
  const units: string[] = ['B', 'KB', 'MB', 'GB', 'TB'];
  let value: number = bytes;
  let unit: number = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value = value / 1024;
    unit++;
  }
  return `${value.toFixed(unit === 0 ? 0 : 1)} ${units[unit]}`;
}
