import { PlayerType } from './Models';

interface ChoiceRow {
  player: string;
  label: string;
  hint: string;
}

/** 播放方式菜单：App 内 / AVPlayer / 外部播放器 / 复制链接。 */
@Component
export struct PlaybackMethodDialog {
  title: string = '';
  onChoose: (player: string) => void = () => {
  };
  onCopy: () => void = () => {
  };
  onClose: () => void = () => {
  };

  private rows: ChoiceRow[] = [
    { player: PlayerType.WEB, label: 'App 内播放（网页）', hint: '使用站点自带播放器' },
    { player: PlayerType.AVPLAYER, label: 'AVPlayer', hint: '内置播放器，支持倍速、全屏、下载缓存' },
    { player: PlayerType.EXTERNAL, label: '外部播放器', hint: '交给 MX Player / VLC 等应用' }
  ];

  build() {
    Column() {
      Blank()
      Column() {
        Text(this.title.length > 0 ? this.title : '选择播放方式')
          .fontSize(16)
          .fontColor('#E8E8EE')
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 16, right: 16, top: 16, bottom: 8 })

        ForEach(this.rows, (row: ChoiceRow) => {
          Column() {
            Text(row.label).fontSize(14).fontColor('#E8E8EE').width('100%')
            Text(row.hint).fontSize(11).fontColor('#A9ADB8').width('100%').margin({ top: 2 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .onClick(() => {
            this.onClose();
            this.onChoose(row.player);
          })
        }, (row: ChoiceRow) => row.player)

        Divider().color('#2A2A33')

        Text('复制链接')
          .fontSize(14)
          .fontColor('#E8E8EE')
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .onClick(() => {
            this.onClose();
            this.onCopy();
          })

        Text('取消')
          .fontSize(14)
          .fontColor('#A9ADB8')
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 12, bottom: 20 })
          .onClick(() => this.onClose())
      }
      .width('100%')
      .backgroundColor('#1A1A20')
      .borderRadius({ topLeft: 16, topRight: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('rgba(0,0,0,0.5)')
    .onClick(() => this.onClose())
  }
}
