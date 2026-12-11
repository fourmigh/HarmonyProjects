/** 一层进度：fraction 自动限制在 0..1，颜色由调用方传入。 */
export interface ProgressLayer {
  fraction: number;
  color: string;
}

/**
 * 多段进度条：
 * - 底层是 trackColor，表示总长度；
 * - layers 按顺序叠加，后面的画在上面；
 * - 观看历史里浅色是下载进度、实色是观看进度。
 */
@Component
export struct MultiProgressBar {
  @Prop layers: ProgressLayer[] = [];
  @Prop trackColor: string = '#2A2A33';
  barHeight: number = 3;
  radius: number = 2;

  private clamp(fraction: number): number {
    if (!isFinite(fraction) || fraction <= 0) {
      return 0;
    }
    return fraction >= 1 ? 100 : fraction * 100;
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height(this.barHeight)
        .borderRadius(this.radius)
        .backgroundColor(this.trackColor)

      ForEach(this.layers, (layer: ProgressLayer) => {
        Row()
          .width(`${this.clamp(layer.fraction)}%`)
          .height(this.barHeight)
          .borderRadius(this.radius)
          .backgroundColor(layer.color)
      }, (layer: ProgressLayer, index: number) => `${index}-${layer.color}`)
    }
    .width('100%')
    .height(this.barHeight)
  }
}
