import { DEFAULT_ACCENT } from '@caojun/widgets-theme';
import { SegmentedOption } from '@caojun/widgets-segmented-common';

/**
 * 胶囊分段选择器：选中项主色填充，宽度均分。
 * 支持长按回传（用于长按「AVPlayer」打开播放器设置）。
 */
@Component
export struct SegmentedControl {
  @Prop options: SegmentedOption[] = [];
  @Prop selected: string = '';
  onSelected: (key: string) => void = () => {
  };
  onLongSelected: (key: string) => void = () => {
  };
  @StorageProp('widget.accent') accent: string = DEFAULT_ACCENT;
  @StorageProp('widget.onAccent') onAccent: string = '#FFFFFF';
  @StorageProp('widget.container') container: string = '#23232B';
  @StorageProp('widget.barUnselected') unselectedColor: string = '#A9ADB8';

  build() {
    Row() {
      ForEach(this.options, (option: SegmentedOption) => {
        Stack() {
          Row()
            .width('100%')
            .height('100%')
            .borderRadius(18)
            .backgroundColor(option.key === this.selected ? this.accent : Color.Transparent)

          Text(option.label)
            .fontSize(14)
            .fontWeight(option.key === this.selected ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(option.key === this.selected ? this.onAccent : this.unselectedColor)
            .padding({
              left: 10,
              right: 10
            })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .height(36)
        .layoutWeight(1)
        .borderRadius(18)
        .margin(3)
        .onClick(() => this.onSelected(option.key))
        .gesture(LongPressGesture().onAction(() => this.onLongSelected(option.key)))
      }, (option: SegmentedOption) => option.key)
    }
    .width('100%')
    .padding(3)
    .borderRadius(21)
    .backgroundColor(this.container)
  }
}
