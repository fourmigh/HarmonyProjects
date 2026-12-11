
import { common } from '@kit.AbilityKit';
import { formatBytes, TrafficDay, TrafficUsage, emptyUsage } from './TrafficModels';
import { TrafficStore } from './TrafficStore';

/** 流量面板：今日 / 本周 / 本月汇总 + 本月每日记录。 */
@Component
export struct TrafficPanel {
  @State private usage: TrafficUsage = emptyUsage();
  @State private loading: boolean = false;
  private store: TrafficStore | null = null;
  @StorageProp('widget.accent') accent: string = '#FF7A45';
  @StorageProp('app.surface') surface: string = '#16161C';
  @StorageProp('app.surfaceVariant') surfaceVariant: string = '#23232B';
  @StorageProp('app.onBackground') onBackground: string = '#E8E8EE';
  @StorageProp('app.onSurfaceVariant') onSurfaceVariant: string = '#A9ADB8';

  aboutToAppear(): void {
    const context: common.Context = getContext(this) as common.Context;
    this.store = new TrafficStore(context);
    this.usage = this.store.current();
    this.refresh();
  }

  private async refresh(): Promise<void> {
    if (!this.store || this.loading) {
      return;
    }
    this.loading = true;
    this.usage = await this.store.refresh();
    this.loading = false;
  }

  build() {
    Column() {
      Row() {
        Text('流量').fontSize(16).fontColor(this.onBackground).layoutWeight(1)
        Text(this.loading ? '统计中…' : '刷新')
          .fontSize(13)
          .fontColor(this.accent)
          .onClick(() => this.refresh())
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 8, bottom: 12 })

      Row({ space: 8 }) {
        this.summaryCard('今日', this.usage.todayRx + this.usage.todayTx)
        this.summaryCard('本周', this.usage.weekRx + this.usage.weekTx)
        this.summaryCard('本月', this.usage.monthRx + this.usage.monthTx)
      }
      .width('100%')

      Row() {
        Text(`当前网络：${this.usage.network}`).fontSize(12).fontColor(this.onSurfaceVariant).layoutWeight(1)
        Text('仅供参考').fontSize(11).fontColor(this.onSurfaceVariant)
      }
      .width('100%')
      .padding({ top: 10, bottom: 10 })

      if (this.usage.days.length === 0) {
        Column() {
          Text('还没有每日记录').fontSize(13).fontColor(this.onSurfaceVariant)
          Text('鸿蒙没有系统级按天流量接口，需要 App 运行一段时间后才有数据')
            .fontSize(11)
            .fontColor(this.onSurfaceVariant)
            .textAlign(TextAlign.Center)
            .margin({ top: 6 })
        }
        .width('100%')
        .padding({ top: 40 })
      } else {
        Text('本月每日').fontSize(13).fontColor(this.onSurfaceVariant).width('100%').padding({ bottom: 6 })
        List({ space: 6 }) {
          ForEach(this.usage.days, (day: TrafficDay) => {
            ListItem() {
              Row() {
                Text(day.date).fontSize(12).fontColor(this.onBackground).layoutWeight(1)
                Text(formatBytes(day.rx + day.tx)).fontSize(12).fontColor(this.onSurfaceVariant)
              }
              .width('100%')
              .padding(10)
              .backgroundColor(this.surface)
              .borderRadius(8)
            }
          }, (day: TrafficDay) => day.date)
        }
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  summaryCard(title: string, bytes: number) {
    Column() {
      Text(title).fontSize(11).fontColor(this.onSurfaceVariant)
      Text(formatBytes(bytes)).fontSize(15).fontColor(this.onBackground).margin({ top: 4 })
    }
    .layoutWeight(1)
    .padding(12)
    .backgroundColor(this.surface)
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }
}
