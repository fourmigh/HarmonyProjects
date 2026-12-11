import { DEFAULT_ACCENT } from '@caojun/widgets-theme';

/** 底部导航的一项。icon 由宿主传入自己的资源，避免控件库绑定业务图标。 */
export interface BottomNavItem {
  key: string;
  label: string;
  icon: Resource;
}

/** 底部导航默认高度（vp）。 */
export class BottomNavDefaults {
  static readonly ContentHeight: number = 64;
}

/**
 * 图标 + 文字底部导航：
 * - 选中项有胶囊指示器；
 * - 背景可传半透明色（配合页面延伸到导航栏后）；
 * - 宿主负责处理底部安全区。
 */
@Component
export struct BottomNavBar {
  @Prop items: BottomNavItem[] = [];
  @Prop selected: string = '';
  onSelected: (key: string) => void = () => {
  };
  @Prop containerAlpha: number = 0.82;
  @StorageProp('widget.accent') accent: string = DEFAULT_ACCENT;
  @StorageProp('widget.barUnselected') unselectedColor: string = '#A9ADB8';
  @StorageProp('widget.barIndicator') indicatorColor: string = '#23232B';

  build() {
    Row() {
      ForEach(this.items, (item: BottomNavItem) => {
        Column() {
          Stack() {
            Row()
              .width(52)
              .height(28)
              .borderRadius(14)
              .backgroundColor(item.key === this.selected ? this.indicatorColor : Color.Transparent)

            Image(item.icon)
              .width(22)
              .height(22)
              .fillColor(item.key === this.selected ? this.accent : this.unselectedColor)
              .objectFit(ImageFit.Contain)
          }
          .height(30)

          Text(item.label)
            .fontSize(11)
            .fontColor(item.key === this.selected ? this.accent : this.unselectedColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .onClick(() => this.onSelected(item.key))
      }, (item: BottomNavItem) => item.key)
    }
    .width('100%')
    .height(BottomNavDefaults.ContentHeight)
    .backgroundColor(`rgba(22,22,28,${this.containerAlpha})`)
  }
}
