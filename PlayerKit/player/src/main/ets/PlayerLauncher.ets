import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { Want } from '@kit.AbilityKit';

/** 对外动作：复制链接、交给外部播放器。 */
export class PlayerLauncher {
  static copyLink(context: common.UIAbilityContext, text: string): void {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data);
    } catch (e) {
      // 忽略剪贴板失败
    }
  }

  static openExternal(context: common.UIAbilityContext, url: string): boolean {
    if (url.length === 0) {
      return false;
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      uri: url,
      type: 'video/*'
    };
    try {
      context.startAbility(want);
      return true;
    } catch (e) {
      return false;
    }
  }
}
