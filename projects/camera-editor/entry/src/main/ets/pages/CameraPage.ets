// entry/src/main/ets/pages/CameraPage.ets
import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { CameraPermission } from '../camera/CameraPermission';
import { CameraSession } from '../camera/CameraSession';
import { Logger } from '../common/Logger';

const TAG: string = 'CameraPage';

@Entry
@ComponentV2
struct CameraPage {
  @Local ready: boolean = false;
  @Local busy: boolean = false;
  @Local message: string = '';
  @Local flashOn: boolean = false;
  @Local canFlash: boolean = false;
  @Local zoom: number = 1;
  @Local zoomMin: number = 1;
  @Local zoomMax: number = 1;
  @Local focusVisible: boolean = false;
  @Local focusX: number = 0;
  @Local focusY: number = 0;

  private controller: XComponentController = new XComponentController();
  private camera?: CameraSession;
  private surfaceId: string = '';
  private previewWidth: number = 0;
  private previewHeight: number = 0;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.camera = new CameraSession(context);
  }

  onPageShow(): void {
    if (this.surfaceId.length > 0 && !this.ready) {
      void this.openCamera();
    }
  }

  onPageHide(): void {
    this.ready = false;
    const camera = this.camera;
    if (camera) {
      void camera.release();
    }
  }

  aboutToDisappear(): void {
    this.ready = false;
    const camera = this.camera;
    this.camera = undefined;
    if (camera) {
      void camera.release();
    }
  }

  private async openCamera(): Promise<void> {
    const camera = this.camera;
    if (!camera || this.surfaceId.length === 0) {
      return;
    }
    try {
      await camera.open(this.surfaceId);
      this.ready = true;
      this.canFlash = camera.hasFlash();
      const range = camera.getZoomRange();
      if (range.length >= 2) {
        this.zoomMin = range[0];
        this.zoomMax = range[1];
      }
      this.zoom = 1;
      this.message = '';
    } catch (error) {
      const err = error as BusinessError;
      Logger.error(TAG, `open camera failed: ${err.code}, ${err.message}`);
      this.message = `相机启动失败：${err.message}`;
    }
  }

  private async onShutter(): Promise<void> {
    const camera = this.camera;
    if (!camera || !this.ready || this.busy) {
      return;
    }
    this.busy = true;
    try {
      const path = await camera.takePhoto();
      void router.pushUrl({ url: 'pages/EditorPage', params: { uri: path } });
    } catch (error) {
      const err = error as BusinessError;
      this.message = `拍照失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  private async onSwitch(): Promise<void> {
    const camera = this.camera;
    if (!camera || this.busy) {
      return;
    }
    this.busy = true;
    this.ready = false;
    try {
      await camera.switchCamera();
      this.ready = true;
      this.canFlash = camera.hasFlash();
      const range = camera.getZoomRange();
      if (range.length >= 2) {
        this.zoomMin = range[0];
        this.zoomMax = range[1];
      }
      this.zoom = 1;
      this.flashOn = false;
    } catch (error) {
      const err = error as BusinessError;
      this.message = `切换镜头失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  private onPreviewClick(event: ClickEvent): void {
    const camera = this.camera;
    if (!camera || this.previewWidth <= 0) {
      return;
    }
    this.focusX = event.x as number;
    this.focusY = event.y as number;
    this.focusVisible = true;
    camera.focusAt(this.focusX, this.focusY, this.previewWidth, this.previewHeight);
    setTimeout(() => {
      this.focusVisible = false;
      camera.resetFocus();
    }, 1500);
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .height(36)
          .fontSize(14)
          .backgroundColor('#80000000')
          .fontColor(Color.White)
          .onClick(() => router.back())

        Blank()

        if (this.canFlash) {
          Button(this.flashOn ? '闪光灯 开' : '闪光灯 关')
            .height(36)
            .fontSize(14)
            .backgroundColor('#80000000')
            .fontColor(Color.White)
            .onClick(() => {
              this.flashOn = !this.flashOn;
              this.camera?.setFlash(this.flashOn);
            })
        }
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(Color.Black)

      Stack({ alignContent: Alignment.Center }) {
        XComponent({ type: XComponentType.SURFACE, controller: this.controller })
          .onLoad(async () => {
            const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
            this.surfaceId = this.controller.getXComponentSurfaceId();
            const granted = await CameraPermission.request(context);
            if (!granted) {
              this.message = '相机权限被拒绝，请到系统设置里开启';
              return;
            }
            await this.openCamera();
          })
          .onDestroy(() => {
            this.ready = false;
            const camera = this.camera;
            if (camera) {
              void camera.release();
            }
          })
          .onClick((event: ClickEvent) => this.onPreviewClick(event))
          .width('100%')
          .height('100%')

        if (this.focusVisible) {
          Column()
            .width(72)
            .height(72)
            .border({ width: 2, color: Color.White })
            .position({ x: this.focusX - 36, y: this.focusY - 36 })
        }

        if (this.message.length > 0) {
          Text(this.message)
            .fontSize(13)
            .fontColor(Color.White)
            .backgroundColor('#80000000')
            .padding(8)
            .borderRadius(8)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(Color.Black)
      .onAreaChange((oldArea: Area, newArea: Area) => {
        this.previewWidth = Number(newArea.width);
        this.previewHeight = Number(newArea.height);
      })

      Column({ space: 12 }) {
        Row() {
          Text(`${this.zoom.toFixed(1)}x`)
            .fontSize(12)
            .fontColor(Color.White)
            .width(40)
          Slider({ value: this.zoom, min: this.zoomMin, max: this.zoomMax, step: 0.1 })
            .layoutWeight(1)
            .onChange((value: number) => {
              this.zoom = value;
              this.camera?.zoomTo(value);
            })
        }
        .width('100%')

        Row() {
          Button('切换镜头')
            .height(44)
            .fontSize(14)
            .backgroundColor('#80000000')
            .fontColor(Color.White)
            .onClick(() => {
              void this.onSwitch();
            })

          Blank()

          Button(this.busy ? '处理中…' : '拍照')
            .width(88)
            .height(64)
            .fontSize(17)
            .backgroundColor($r('app.color.accent'))
            .fontColor('#0B0F1A')
            .enabled(this.ready && !this.busy)
            .onClick(() => {
              void this.onShutter();
            })

          Blank()

          Button('返回首页')
            .height(44)
            .fontSize(14)
            .backgroundColor('#80000000')
            .fontColor(Color.White)
            .onClick(() => router.back())
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .backgroundColor(Color.Black)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
  }
}
