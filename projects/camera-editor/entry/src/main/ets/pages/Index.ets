// entry/src/main/ets/pages/Index.ets
import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { DemoAsset } from '../common/DemoAsset';
import { Logger } from '../common/Logger';

const TAG: string = 'Index';

@Entry
@ComponentV2
struct Index {
  @Local message: string = '';
  @Local busy: boolean = false;

  private async openEditor(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.message = '正在准备演示图…';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const path = await DemoAsset.ensure(context);
      void router.pushUrl({ url: 'pages/EditorPage', params: { uri: path } });
      this.message = '';
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `prepare demo failed: ${err.code}, ${err.message}`);
      this.message = `准备演示图失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 20 }) {
      Column({ space: 8 }) {
        Text('Camera Editor')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('相机预览 · 拍照落盘 · 代理图编辑 · Canvas 水印 · C++ 滤镜')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
      }
      .margin({ top: 80 })

      Button('打开相机')
        .width('80%')
        .height(52)
        .fontSize(17)
        .backgroundColor($r('app.color.accent'))
        .fontColor('#0B0F1A')
        .onClick(() => {
          void router.pushUrl({ url: 'pages/CameraPage' });
        })

      Button(this.busy ? '准备中…' : '编辑演示大图（4000×3000）')
        .width('80%')
        .height(52)
        .fontSize(17)
        .backgroundColor($r('app.color.card_background'))
        .fontColor($r('app.color.text_primary'))
        .enabled(!this.busy)
        .onClick(() => {
          void this.openEditor();
        })

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .padding({ left: 32, right: 32 })
      }

      Blank()

      Text('演示图来自 rawfile，30 秒内可完成一次导出；相机功能需真机。')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .padding({ left: 32, right: 32, bottom: 32 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
