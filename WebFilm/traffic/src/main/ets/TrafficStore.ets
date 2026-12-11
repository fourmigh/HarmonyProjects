import { preferences } from '@kit.ArkData';
import { connection, statistics } from '@kit.NetworkKit';import { common } from '@kit.AbilityKit';
import { emptyUsage, TrafficDay, TrafficUsage } from './TrafficModels';

/**
 * 本应用流量统计。
 *
 * 鸿蒙没有 Android 那种按天查询历史 bucket 的系统 API，
 * 这里读取 uid 累计字节数，在每次刷新时把增量写进按天记录，
 * 从而得到今日 / 本周 / 本月和月历数据。
 */
export class TrafficStore {
  private static readonly PREFS: string = 'traffic_stats';
  private static readonly KEY_DAYS: string = 'days';
  private static readonly KEY_LAST_RX: string = 'last_rx';
  private static readonly KEY_LAST_TX: string = 'last_tx';

  private store: preferences.Preferences;
  private uid: number;

  constructor(context: common.Context) {
    this.store = preferences.getPreferencesSync(context, { name: TrafficStore.PREFS });
    this.uid = context.applicationInfo.uid;
  }

  async refresh(): Promise<TrafficUsage> {
    const days: TrafficDay[] = this.loadDays();
    let rx: number = 0;
    let tx: number = 0;
    try {
      rx = await statistics.getUidRxBytes(this.uid);
      tx = await statistics.getUidTxBytes(this.uid);
    } catch (e) {
      rx = 0;
      tx = 0;
    }
    const lastRx: number = this.store.getSync(TrafficStore.KEY_LAST_RX, 0) as number;
    const lastTx: number = this.store.getSync(TrafficStore.KEY_LAST_TX, 0) as number;
    let deltaRx: number = rx - lastRx;
    let deltaTx: number = tx - lastTx;
    if (deltaRx < 0 || deltaTx < 0) {
      // 系统累计值重置（例如重装），重新开始记录
      deltaRx = rx;
      deltaTx = tx;
    }
    if (deltaRx > 0 || deltaTx > 0) {
      this.addToday(days, deltaRx, deltaTx);
    }
    this.store.putSync(TrafficStore.KEY_LAST_RX, rx);
    this.store.putSync(TrafficStore.KEY_LAST_TX, tx);
    this.store.putSync(TrafficStore.KEY_DAYS, JSON.stringify(days));
    this.store.flush();
    return this.summarize(days, this.networkLabel());
  }

  /** 只读当前汇总，不刷新累计值。 */
  current(): TrafficUsage {
    return this.summarize(this.loadDays(), this.networkLabel());
  }

  private loadDays(): TrafficDay[] {
    const raw: string = this.store.getSync(TrafficStore.KEY_DAYS, '') as string;
    if (raw.length === 0) {
      return [];
    }
    try {
      const list: TrafficDay[] = JSON.parse(raw) as TrafficDay[];
      return Array.isArray(list) ? list : [];
    } catch (e) {
      return [];
    }
  }

  private dateKey(date: Date): string {
    const year: number = date.getFullYear();
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    const mm: string = month < 10 ? `0${month}` : `${month}`;
    const dd: string = day < 10 ? `0${day}` : `${day}`;
    return `${year}-${mm}-${dd}`;
  }

  private addToday(days: TrafficDay[], rx: number, tx: number): void {
    const key: string = this.dateKey(new Date());
    const existing: TrafficDay | undefined = days.find((item: TrafficDay) => item.date === key);
    if (existing) {
      existing.rx += rx;
      existing.tx += tx;
      return;
    }
    days.push({ date: key, rx: rx, tx: tx });
    days.sort((a: TrafficDay, b: TrafficDay) => a.date < b.date ? -1 : (a.date > b.date ? 1 : 0));
    // 只保留最近 92 天
    while (days.length > 92) {
      days.shift();
    }
  }

  private summarize(days: TrafficDay[], network: string): TrafficUsage {
    const usage: TrafficUsage = emptyUsage();
    usage.network = network;
    const today: Date = new Date();
    const todayKey: string = this.dateKey(today);
    const monthKey: string = todayKey.substring(0, 7);
    const weekStart: Date = new Date(today.getTime() - 6 * 86400000);
    const weekKey: string = this.dateKey(weekStart);
    const monthDays: TrafficDay[] = [];

    for (let i = 0; i < days.length; i++) {
      const day: TrafficDay = days[i];
      if (day.date === todayKey) {
        usage.todayRx = day.rx;
        usage.todayTx = day.tx;
      }
      if (day.date >= weekKey && day.date <= todayKey) {
        usage.weekRx += day.rx;
        usage.weekTx += day.tx;
      }
      if (day.date.startsWith(monthKey)) {
        usage.monthRx += day.rx;
        usage.monthTx += day.tx;
        monthDays.push(day);
      }
    }
    usage.days = monthDays;
    return usage;
  }

  private networkLabel(): string {
    try {
      const handle: connection.NetHandle = connection.getDefaultNetSync();
      if (!handle || handle.netId === 0) {
        return '无网络';
      }
      const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(handle);
      const bearers: connection.NetBearType[] = caps.bearerTypes;
      if (bearers.indexOf(connection.NetBearType.BEARER_WIFI) >= 0) {
        return 'WiFi';
      }
      if (bearers.indexOf(connection.NetBearType.BEARER_CELLULAR) >= 0) {
        return '移动数据';
      }
      if (bearers.indexOf(connection.NetBearType.BEARER_ETHERNET) >= 0) {
        return '有线网络';
      }
      return '其他';
    } catch (e) {
      return '未知';
    }
  }
}
