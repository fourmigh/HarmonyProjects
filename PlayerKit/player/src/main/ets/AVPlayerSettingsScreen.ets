import { common } from '@kit.AbilityKit';
import { PlayerPreferences } from './PlayerPreferences';
import { PlayerTheme } from './PlayerTheme';

interface ControlItem {
  key: string;
  label: string;
  def: boolean;
}

/** 「AVPlayer 设置」：单独开关控制栏按钮，对应 Android 的 Media3 设置。 */
@Component
export struct AVPlayerSettingsScreen {
  @State private items: ControlItem[] = [];
  @State private gestures: boolean = false;
  onOpenGestures: () => void = () => {
  };

  private prefs: PlayerPreferences | null = null;

  aboutToAppear(): void {
    this.prefs = new PlayerPreferences(getContext(this) as common.Context);
    this.items = [
      { key: PlayerPreferences.KEY_SHOW_PLAY_PAUSE, label: '播放 / 暂停', def: true },
      { key: PlayerPreferences.KEY_SHOW_REWIND, label: '快退', def: true },
      { key: PlayerPreferences.KEY_SHOW_FAST_FORWARD, label: '快进', def: true },
      { key: PlayerPreferences.KEY_SHOW_PREVIOUS, label: '上一集', def: true },
      { key: PlayerPreferences.KEY_SHOW_NEXT, label: '下一集', def: true },
      { key: PlayerPreferences.KEY_SHOW_TIME, label: '时间', def: true },
      { key: PlayerPreferences.KEY_SHOW_PROGRESS, label: '进度条', def: true },
      { key: PlayerPreferences.KEY_SHOW_SETTINGS, label: '倍速 / 设置菜单', def: true },
      { key: PlayerPreferences.KEY_SHOW_FULLSCREEN, label: '全屏', def: true },
      { key: PlayerPreferences.KEY_SHOW_BUFFERING, label: '缓冲圈', def: true }
    ];
  }

  private isOn(item: ControlItem): boolean {
    return this.prefs ? this.prefs.isControlVisible(item.key, item.def) : item.def;
  }

  build() {
    Column() {
      Text('AVPlayer 设置')
        .fontSize(18)
        .fontColor('#E8E8EE')
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 8 })

      List() {
        ForEach(this.items, (item: ControlItem) => {
          ListItem() {
            Row() {
              Text(item.label).fontSize(14).fontColor('#E8E8EE').layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.isOn(item) })
                .selectedColor(PlayerTheme.accent)
                .onChange((isOn: boolean) => {
                  if (this.prefs) {
                    this.prefs.setControlVisible(item.key, isOn);
                  }
                  this.items = this.items.slice();
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          }
        }, (item: ControlItem) => item.key)

        ListItem() {
          Row() {
            Text('手势与播放').fontSize(14).fontColor(PlayerTheme.accent).layoutWeight(1)
            Text('›').fontSize(18).fontColor('#A9ADB8')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .onClick(() => this.onOpenGestures())
        }
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#16161C')
  }
}
