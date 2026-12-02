// entry/src/main/ets/pages/EditorPage.ets
import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { EditSession } from '../edit/EditSession';
import { FilterId } from '../edit/EditTypes';
import { centerCrop, toCropRatio } from '../edit/Crop';
import { Logger } from '../common/Logger';

const TAG: string = 'EditorPage';
const FILTERS: FilterId[] = ['gray', 'bright', 'invert', 'original'];

@Entry
@ComponentV2
struct EditorPage {
  @Local preview: image.PixelMap | undefined = undefined;
  @Local busy: boolean = false;
  @Local opCount: number = 0;
  @Local message: string = '';
  @Local filterIndex: number = 0;
  @Local exportedUri: string = '';

  private session: EditSession = new EditSession();
  private displayCopies: image.PixelMap[] = [];
  private sourcePath: string = '';

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object>;
    const uri = params?.['uri'] as string;
    if (!uri || uri.length === 0) {
      this.message = '没有拿到图片路径';
      return;
    }
    this.sourcePath = uri;
    void this.load();
  }

  aboutToDisappear(): void {
    this.session.release();
    for (let i = 0; i < this.displayCopies.length; i++) {
      this.displayCopies[i].release();
    }
    this.displayCopies = [];
  }

  private async load(): Promise<void> {
    this.busy = true;
    try {
      await this.session.load(this.sourcePath);
      this.refreshPreview();
      this.message = '代理图 1600px，导出时按操作清单重放原图';
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `load failed: ${err.code}, ${err.message}`);
      this.message = `加载失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  /** PixelMap 可能被就地修改，这里克隆一份给 Image，确保每次都触发刷新。 */
  private refreshPreview(): void {
    const current = this.session.preview;
    if (!current) {
      this.preview = undefined;
      return;
    }
    const next = current.cloneSync();
    this.preview = next;
    this.displayCopies.push(next);
    this.opCount = this.session.opCount;
    while (this.displayCopies.length > 2) {
      const old = this.displayCopies.shift();
      if (old) {
        setTimeout(() => {
          try {
            old.release();
          } catch (error) {
            Logger.warn(TAG, 'release display copy failed');
          }
        }, 500);
      }
    }
  }

  private async run(task: () => Promise<image.PixelMap | undefined>): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      await task();
      this.refreshPreview();
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `edit failed: ${err.code}, ${err.message}`);
      this.message = `操作失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  private onCrop(): void {
    void this.run(async () => {
      const current = this.session.preview;
      if (!current) {
        return undefined;
      }
      const info = await current.getImageInfo();
      const rect = centerCrop(info.size.width, info.size.height, 1);
      const ratio = toCropRatio(rect, info.size.width, info.size.height);
      this.message = `裁剪 1:1 → ${rect.width}×${rect.height}`;
      return await this.session.commit({
        kind: 'crop',
        x: rect.x,
        y: rect.y,
        width: rect.width,
        height: rect.height,
        xRatio: ratio.xRatio,
        yRatio: ratio.yRatio,
        widthRatio: ratio.widthRatio,
        heightRatio: ratio.heightRatio
      });
    });
  }

  private onRotate(): void {
    void this.run(async () => {
      this.message = '逆时针旋转 90°';
      return await this.session.commit({ kind: 'rotate', angle: 90 });
    });
  }

  private onMirror(): void {
    void this.run(async () => {
      this.message = '水平镜像';
      return await this.session.commit({ kind: 'flip', horizontal: true });
    });
  }

  private onFilter(): void {
    void this.run(async () => {
      this.filterIndex = (this.filterIndex + 1) % FILTERS.length;
      const id = FILTERS[this.filterIndex];
      this.message = `滤镜：${id}`;
      return await this.session.setFilter(id);
    });
  }

  private onBrightness(): void {
    void this.run(async () => {
      this.message = '亮度 ×1.1（Worker）';
      return await this.session.addBrightness(1.1);
    });
  }

  private onWatermark(): void {
    void this.run(async () => {
      this.message = '文字水印：Camera Editor';
      return await this.session.addWatermark('Camera Editor');
    });
  }

  private onNativeGray(): void {
    void this.run(async () => {
      this.message = 'C++ 滤镜：OH_Filter 灰度';
      return await this.session.commit({ kind: 'nativeFilter' });
    });
  }

  private onUndo(): void {
    void this.run(async () => {
      this.message = '撤销一步';
      return await this.session.undo();
    });
  }

  private onReset(): void {
    void this.run(async () => {
      this.message = '回到原图';
      this.filterIndex = 0;
      this.exportedUri = '';
      return await this.session.resetAll();
    });
  }

  private async onExport(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.message = '导出中…';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const path = `${context.cacheDir}/edited_${Date.now()}.jpg`;
      const start = Date.now();
      await this.session.export(path, 90);
      this.exportedUri = `file://${path}`;
      this.message = `导出完成：${Date.now() - start}ms（${path}）`;
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `export failed: ${err.code}, ${err.message}`);
      this.message = `导出失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  private async saveToGallery(): Promise<void> {
    if (this.exportedUri.length === 0) {
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const helper = photoAccessHelper.getPhotoAccessHelper(context);
      const request = photoAccessHelper.MediaAssetChangeRequest.createImageAssetRequest(context, this.exportedUri);
      await helper.applyChanges(request);
      this.message = `已保存到图库：${request.getAsset().uri}`;
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `save failed: ${err.code}, ${err.message}`);
      this.message = `保存失败：${err.message}`;
    }
  }

  @Builder
  private actionButton(label: string, action: () => void) {
    Button(label)
      .layoutWeight(1)
      .height(40)
      .fontSize(13)
      .backgroundColor($r('app.color.card_background'))
      .fontColor($r('app.color.text_primary'))
      .enabled(!this.busy)
      .onClick(() => action())
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .height(34)
          .fontSize(13)
          .backgroundColor($r('app.color.card_background'))
          .fontColor($r('app.color.text_primary'))
          .onClick(() => this.getUIContext().getRouter().back())

        Text('修图工作台')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ left: 12 })

        Blank()

        Text(`操作 ${this.opCount}`)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      Stack({ alignContent: Alignment.Center }) {
        if (this.preview) {
          Image(this.preview)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
        } else {
          LoadingProgress()
            .width(48)
            .height(48)
            .color($r('app.color.accent'))
        }
        if (this.busy) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color($r('app.color.accent'))
        }
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor('#05070C')
      .margin({ left: 12, right: 12 })
      .borderRadius(12)

      Text(this.message)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 4 })
        .maxLines(2)

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          this.actionButton('裁剪 1:1', () => this.onCrop())
          this.actionButton('旋转 90°', () => this.onRotate())
          this.actionButton('水平镜像', () => this.onMirror())
          this.actionButton(`滤镜 ${FILTERS[this.filterIndex]}`, () => this.onFilter())
        }
        .width('100%')

        Row({ space: 8 }) {
          this.actionButton('提亮 ×1.1', () => this.onBrightness())
          this.actionButton('加文字水印', () => this.onWatermark())
          this.actionButton('C++ 灰度', () => this.onNativeGray())
          this.actionButton('撤销', () => this.onUndo())
        }
        .width('100%')

        Row({ space: 8 }) {
          this.actionButton('回到原图', () => this.onReset())

          Button('导出 JPEG')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .backgroundColor($r('app.color.accent'))
            .fontColor('#0B0F1A')
            .enabled(!this.busy)
            .onClick(() => {
              void this.onExport();
            })

          SaveButton({
            icon: SaveIconStyle.FULL_FILLED,
            text: SaveDescription.SAVE_IMAGE,
            buttonType: ButtonType.Capsule
          })
            .height(44)
            .enabled(this.exportedUri.length > 0)
            .onClick((event: ClickEvent, result: SaveButtonOnClickResult) => {
              if (result === SaveButtonOnClickResult.SUCCESS) {
                void this.saveToGallery();
              }
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
