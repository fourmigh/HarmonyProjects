import { common } from '@kit.AbilityKit';
import { PlayerPreferences } from './PlayerPreferences';
import { PlayerTheme } from './PlayerTheme';

/** 「手势与播放」：亮度、音量、滑动快进、长按倍速。 */
@Component
export struct PlayerGestureSettingsScreen {
  @State private brightnessOn: boolean = true;
  @State private volume: boolean = true;
  @State private seek: boolean = true;
  @State private longPress: boolean = true;
  @State private hint: boolean = true;
  @State private seekRange: number = 120;
  @State private longPressSpeed: number = 2.0;

  private prefs: PlayerPreferences | null = null;

  aboutToAppear(): void {
    this.prefs = new PlayerPreferences(getContext(this) as common.Context);
    this.brightnessOn = this.prefs.getGestureBrightness();
    this.volume = this.prefs.getGestureVolume();
    this.seek = this.prefs.getGestureSeek();
    this.longPress = this.prefs.getGestureLongPressSpeed();
    this.hint = this.prefs.getGestureHint();
    this.seekRange = this.prefs.getSeekRangeSeconds();
    this.longPressSpeed = this.prefs.getLongPressSpeed();
  }

  private save(): void {
    if (!this.prefs) {
      return;
    }
    this.prefs.setGestureBrightness(this.brightnessOn);
    this.prefs.setGestureVolume(this.volume);
    this.prefs.setGestureSeek(this.seek);
    this.prefs.setGestureLongPressSpeed(this.longPress);
    this.prefs.setGestureHint(this.hint);
    this.prefs.setSeekRangeSeconds(this.seekRange);
    this.prefs.setLongPressSpeed(this.longPressSpeed);
  }

  build() {
    Column() {
      Text('手势与播放')
        .fontSize(18)
        .fontColor('#E8E8EE')
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 8 })

      Scroll() {
        Column() {
          this.switchRow('左侧上下滑调亮度', this.brightnessOn, (value: boolean) => {
            this.brightnessOn = value;
            this.save();
          })
          this.switchRow('右侧上下滑调音量', this.volume, (value: boolean) => {
            this.volume = value;
            this.save();
          })
          this.switchRow('横向滑动快进 / 快退', this.seek, (value: boolean) => {
            this.seek = value;
            this.save();
          })
          this.switchRow('长按临时倍速', this.longPress, (value: boolean) => {
            this.longPress = value;
            this.save();
          })
          this.switchRow('手势进行时显示提示', this.hint, (value: boolean) => {
            this.hint = value;
            this.save();
          })

          Row() {
            Text('全屏宽度对应时长').fontSize(14).fontColor('#E8E8EE').layoutWeight(1)
            Text(`${this.seekRange} 秒`).fontSize(13).fontColor('#A9ADB8')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 4 })

          Slider({ value: this.seekRange, min: 30, max: 600, step: 30 })
            .selectedColor(PlayerTheme.accent)
            .width('100%')
            .padding({ left: 16, right: 16 })
            .onChange((value: number) => {
              this.seekRange = Math.round(value);
              this.save();
            })

          Row() {
            Text('长按倍速值').fontSize(14).fontColor('#E8E8EE').layoutWeight(1)
            Text(`${this.longPressSpeed.toFixed(1)}x`).fontSize(13).fontColor('#A9ADB8')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 4 })

          Slider({ value: this.longPressSpeed, min: 1.25, max: 3, step: 0.25 })
            .selectedColor(PlayerTheme.accent)
            .width('100%')
            .padding({ left: 16, right: 16 })
            .onChange((value: number) => {
              this.longPressSpeed = Math.round(value * 100) / 100;
              this.save();
            })
        }
        .width('100%')
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#16161C')
  }

  @Builder
  switchRow(label: string, value: boolean, onChange: (value: boolean) => void) {
    Row() {
      Text(label).fontSize(14).fontColor('#E8E8EE').layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: value })
        .selectedColor(PlayerTheme.accent)
        .onChange((isOn: boolean) => onChange(isOn))
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
  }
}
