#import <CoreImage/CoreImage.h>
#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>
#import "enhance.h"
#import "temporal.h"
#import "merge.h"
@interface KeyStrip:NSView
@property NSUInteger modes;
@property NSRect folderRect;
@property(copy) void (^openPhotos)(void);
@property NSInteger flash;
@end
@implementation KeyStrip
-(NSView*)hitTest:(NSPoint)p{return NSPointInRect([self convertPoint:p fromView:self.superview],_folderRect)?self:nil;}
-(void)resetCursorRects{[self addCursorRect:_folderRect cursor:NSCursor.pointingHandCursor];}
-(void)mouseDown:(NSEvent*)e{if(_openPhotos && e.clickCount==1)_openPhotos();}
-(BOOL)acceptsFirstMouse:(NSEvent*)event{return YES;}
-(void)drawRect:(NSRect)dirty{
 CGFloat width=self.bounds.size.width;
 NSArray *keys=@[@"S",@"H",@"N",@"B",@"F",@"Пробел",@"Esc",@"O",@"Z",@"Shift+S",@"M"];
 NSString *z=(_modes&512)?@"Лупа 8×":(_modes&256)?@"Лупа 4×":@"Лупа";
 NSArray *titles=@[@"Фото",@"Резкость",@"Шумоподавление",@"Оригинал",@"Весь экран",@"Заполнить",@"Выйти",@"Папка",z,@"Крупнее",@"Макс."];
 BOOL small=width<1240;
 if(small)titles=@[@"Фото",@"Резкость",@"Шум",@"Оригинал",@"Экран",@"Кадр",@"Выход",@"Папка",z,@"Крупнее",@"Макс."];
 NSFont *font=[NSFont systemFontOfSize:small?11:12 weight:NSFontWeightMedium];
 NSFont *bold=[NSFont systemFontOfSize:small?11:12 weight:NSFontWeightBold];
 CGFloat kw[11],tw[11],gap=width<560?5:small?8:13; int order[]={0,9,10,1,2,3,4,5,6,7,8};
 for(int i=0;i<11;i++){
 kw[i]=MAX(19,ceil([keys[i] sizeWithAttributes:@{NSFontAttributeName:bold}].width)+9);
 tw[i]=(i==7?20:0)+ceil([titles[i] sizeWithAttributes:@{NSFontAttributeName:font}].width);}
 int rows=width<560?3:width<970?2:1;
 for(int r=0;r<rows;r++){
 int a=rows==3?(r==0?0:r==1?3:7):r?5:0,b=rows==3?(r==0?3:r==1?7:11):rows==2&&!r?5:11;
 CGFloat total=-gap;
 for(int j=a;j<b;j++)total+=kw[order[j]]+5+tw[order[j]]+gap;
 CGFloat x=floor((width-total)/2),y=8+25*(rows-1-r);
 [[NSColor colorWithWhite:0 alpha:.38]setFill];
 [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x-9,y-4,total+18,26) xRadius:9 yRadius:9]fill];
 for(int j=a;j<b;j++){int i=order[j];
 if(i==7){
 NSRect hit=NSMakeRect(x-4,y-4,kw[i]+tw[i]+13,26);
 if(!NSEqualRects(hit,_folderRect)){_folderRect=hit;[self.window invalidateCursorRectsForView:self];}}
 BOOL on=(_modes&(i==9?2048:1<<i)),press=_flash==i+1;
 NSColor *mint=[NSColor colorWithRed:.42 green:1 blue:.84 alpha:.95];
 NSColor *fg=on?mint:[NSColor colorWithWhite:1 alpha:.82];
 [(press?NSColor.whiteColor:on?mint:[NSColor colorWithWhite:1 alpha:.21])setFill];
 [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x,y,kw[i],18) xRadius:5 yRadius:5]fill];
 [keys[i] drawAtPoint:NSMakePoint(x+floor((kw[i]-[keys[i] sizeWithAttributes:@{NSFontAttributeName:bold}].width)/2),y+2) withAttributes:@{NSFontAttributeName:bold,NSForegroundColorAttributeName:(on||press)?NSColor.blackColor:NSColor.whiteColor}];
 x+=kw[i]+5;
 if(i==7){
 [fg setStroke];NSBezierPath *path=[NSBezierPath bezierPath];path.lineWidth=1.35;path.lineJoinStyle=NSLineJoinStyleRound;
 [path moveToPoint:NSMakePoint(x+1,y+4)];
 for(NSValue *v in @[@(NSMakePoint(1,15)),@(NSMakePoint(6,15)),@(NSMakePoint(8,13)),@(NSMakePoint(15,13)),@(NSMakePoint(15,4))]){NSPoint p=v.pointValue;[path lineToPoint:NSMakePoint(x+p.x,y+p.y)];}
 [path closePath];[path moveToPoint:NSMakePoint(x+1,y+11)];[path lineToPoint:NSMakePoint(x+15,y+11)];[path stroke];x+=20;}
 [titles[i] drawAtPoint:NSMakePoint(x,y+2) withAttributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:fg}];
 x+=tw[i]+gap;
 }
 }}
@end
@interface Scope:NSObject<NSApplicationDelegate,NSWindowDelegate,AVCaptureVideoDataOutputSampleBufferDelegate>
@end
@implementation Scope {
 BOOL closing; NSTimer *uiTimer,*deviceTimer; id keyMonitor; AVCaptureVideoDataOutput *activeOutput; NSWindow *w; KeyStrip *strip; BOOL focus; int pulse;
 AVCaptureSession *session;
 int zoom; CALayer *lens,*marker,*preview; CIContext *ctx; BOOL fill,raw;
 NSTextField *label,*hud; NSData *history; CIImage *cleanShot; double cost;int intervals; NSMutableArray *burst;int anchor,rowBytes; BOOL large; BOOL noise; double start,score,peak,fps; int count,left; double best; CIImage *chosen; BOOL showResult;
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app{return YES;}
- (void)applicationDidFinishLaunching:(NSNotification*)n {
 noise=YES; w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,900,620) styleMask:15 backing:NSBackingStoreBuffered defer:NO];
 w.releasedWhenClosed=NO; w.delegate=self; w.title=@"Микроскоп"; w.minSize=NSMakeSize(400,300);
 w.backgroundColor=NSColor.blackColor;
 w.contentView.wantsLayer=YES;
 label=[NSTextField labelWithString:@"Разрешите доступ к камере"];
 label.textColor=NSColor.whiteColor; label.alignment=NSTextAlignmentCenter;
 label.frame=NSMakeRect(0,295,900,30); label.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin|NSViewMaxYMargin;
 lens=[CALayer layer];marker=[CALayer layer];
 for(CALayer *layer in @[lens,marker]){layer.hidden=YES;layer.borderWidth=2;layer.borderColor=[NSColor colorWithRed:.42 green:1 blue:.84 alpha:.95].CGColor;[w.contentView.layer addSublayer:layer];}
 lens.cornerRadius=15;lens.masksToBounds=YES;marker.cornerRadius=4;
 [w.contentView addSubview:label]; [w center]; [w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
 hud=[NSTextField labelWithString:@""];
 hud.frame=NSMakeRect(12,14,380,28);hud.backgroundColor=[NSColor colorWithWhite:0 alpha:0.72];hud.drawsBackground=YES;hud.textColor=NSColor.whiteColor;hud.font=[NSFont monospacedDigitSystemFontOfSize:15 weight:NSFontWeightMedium];hud.hidden=YES;
 [w.contentView addSubview:hud];
 strip=[[KeyStrip alloc]initWithFrame:NSMakeRect(0,4,900,88)];
 strip.autoresizingMask=NSViewWidthSizable|NSViewMaxYMargin;
 strip.toolTip=@"Открыть снимки в Finder · O";
 __weak Scope *owner=self; strip.openPhotos=^{[owner openFolder];};
 [w.contentView addSubview:strip];
 uiTimer=[NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer*t){[self refresh];}];
 [self refresh];
 ctx=[CIContext contextWithOptions:nil];
 w.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
 keyMonitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent*(NSEvent*e){
 if(e.isARepeat)return e;
 NSUInteger k=[@[@1,@4,@45,@11,@3,@49,@53] indexOfObject:@(e.keyCode)];
 if(k!=NSNotFound){self->strip.flash=k+1;self->pulse=3;[self->strip setNeedsDisplay:YES];}
 switch(e.keyCode){
 case 6:[self zoomTo:self->zoom==0?4:self->zoom==4?8:0];return nil;
 case 21:case 28:{int n=e.keyCode==21?4:8;[self zoomTo:self->zoom==n?0:n];return nil;}
 case 31:[self openFolder];return nil;
 case 46:case 1:if(self->session.running && !self->left){self->large=(e.modifierFlags&NSEventModifierFlagShift)!=0;self->burst=e.keyCode==46?[NSMutableArray array]:nil;self->left=self->burst?16:8;self->strip.flash=self->burst?11:self->large?10:1;self->pulse=3;self->best=-1;self->chosen=nil;self->showResult=YES;self->hud.hidden=NO;self->hud.stringValue=@"  Снимаю серию…";}return nil;
 case 4:self->focus=!self->focus;self->hud.hidden=!(self->focus||self->showResult);self->score=self->peak=0;return nil;
 case 45:self->noise=!self->noise;self->raw=NO;return nil;
 case 49:self->fill=!self->fill; self->preview.contentsGravity=self->fill?kCAGravityResizeAspectFill:kCAGravityResizeAspect;return nil;
 case 11:self->raw=!self->raw;return nil;
 case 3:[self->w toggleFullScreen:nil];return nil;
 case 53:if(self->zoom){[self zoomTo:0];return nil;}if(self->w.styleMask&NSWindowStyleMaskFullScreen)[self->w toggleFullScreen:nil];return nil;
 case 12:if(e.modifierFlags&NSEventModifierFlagCommand)[NSApp terminate:nil];break;
 }return e;}];
 [w.contentView addGestureRecognizer:[[NSClickGestureRecognizer alloc]initWithTarget:self action:@selector(clicked:)]];
 ((NSClickGestureRecognizer*)w.contentView.gestureRecognizers.lastObject).numberOfClicksRequired=2;
 [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL ok){
 dispatch_async(dispatch_get_main_queue(), ^{
 if(self->closing)return;
 if(!ok){self->label.stringValue=@"Разрешите доступ в настройках конфиденциальности → Камера и откройте приложение снова";return;}
 self->deviceTimer=[NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer*t){[self check];}];
 [self check];
 });}];
}
-(NSURL*)photoFolder{return [[[NSFileManager.defaultManager URLsForDirectory:NSPicturesDirectory inDomains:NSUserDomainMask]firstObject] URLByAppendingPathComponent:@"Микроскоп" isDirectory:YES];}
-(void)openFolder{
 strip.flash=8;pulse=3;[strip setNeedsDisplay:YES];
 NSURL *dir=[self photoFolder]; NSError *error=nil;
 if(![NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&error] || ![NSWorkspace.sharedWorkspace openURL:dir]){
 NSAlert *alert=[NSAlert new];alert.messageText=@"Не удалось открыть папку снимков";alert.informativeText=error.localizedDescription?:dir.path;[alert beginSheetModalForWindow:w completionHandler:nil];}
}
-(void)stopVideo{
 [activeOutput setSampleBufferDelegate:nil queue:NULL];activeOutput=nil;
 [session stopRunning];session=nil;
 lens.hidden=marker.hidden=YES;lens.contents=nil; [preview removeFromSuperlayer];preview=nil;
 history=nil;burst=nil;cleanShot=nil;chosen=nil;left=0;showResult=NO;start=0;count=0;score=peak=fps=0;
}
-(void)shutdown{
 if(closing)return;
 closing=YES;
 [uiTimer invalidate];[deviceTimer invalidate];uiTimer=nil;deviceTimer=nil;
 if(keyMonitor){[NSEvent removeMonitor:keyMonitor];keyMonitor=nil;}
 strip.openPhotos=nil;
 [self stopVideo];
}
-(void)windowWillClose:(NSNotification*)n{[self shutdown];}
-(void)applicationWillTerminate:(NSNotification*)n{[self shutdown];}
-(void)refresh{
 if(closing)return;
 NSUInteger flags=(zoom==8?768:zoom?256:0)|(left?(burst?1024:large?2048:1):0)|(focus?2:0)|(noise&&!raw?4:0)|(raw?8:0)|((w.styleMask&NSWindowStyleMaskFullScreen)?16:0)|(fill?32:0);
 if(pulse && --pulse==0){strip.flash=0;[strip setNeedsDisplay:YES];}
 if(flags!=strip.modes){strip.modes=flags;[strip setNeedsDisplay:YES];}
 CGFloat y=strip.bounds.size.width<560?90:strip.bounds.size.width<970?65:41;
 if(hud.frame.origin.y!=y)[hud setFrameOrigin:NSMakePoint(10,y)];
 hud.hidden=!(focus||showResult);
}
-(void)savePicture:(CIImage*)original{
 NSArray *shots=[burst copy];burst=nil;int reference=anchor,stride=rowBytes;
 BOOL denoise=cleanShot!=nil;CIImage *source=cleanShot?:original;int scale=shots?4:large?3:2;
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
 NSFileManager *fm=NSFileManager.defaultManager;
 NSURL *dir=[self photoFolder];
 NSError *err=nil;
 BOOL ok=[fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&err];
 NSDateFormatter *fmt=[NSDateFormatter new];fmt.dateFormat=@"yyyy-MM-dd HH-mm-ss-SSS";
 NSString *name=[fmt stringFromDate:NSDate.date];
 CIImage *input=source;
 if(shots){
 NSData *data=mergeFrames(shots,reference,stride,original.extent.size.width,original.extent.size.height);
 CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 input=[[CIImage imageWithBitmapData:data bytesPerRow:stride size:original.extent.size format:kCIFormatBGRA8 colorSpace:cs] imageByApplyingOrientation:kCGImagePropertyOrientationDown];
 CGColorSpaceRelease(cs);}
 CIImage *pic=enhance(input,shots?YES:denoise,scale);
 CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 { CIImage *im=pic;
 NSURL *url=[dir URLByAppendingPathComponent:[name stringByAppendingString:scale==4?@" MAX 2560x1920.png":scale==3?@" 1920x1440.png":@" 1280x960.png"]];
 if(ok)ok=[self->ctx writePNGRepresentationOfImage:im toURL:url format:kCIFormatRGBA8 colorSpace:rgb options:@{} error:&err];}
 CGColorSpaceRelease(rgb);
 dispatch_async(dispatch_get_main_queue(),^{self->hud.stringValue=ok?@"  Сохранено в «Изображения → Микроскоп»":@"  Ошибка записи снимка";
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{if(!self->left)self->showResult=NO;});});
 });
}
-(void)zoomTo:(int)scale{
 zoom=scale;strip.flash=9;pulse=3;
 lens.hidden=marker.hidden=!zoom;
 if(!zoom)lens.contents=nil;
 [self refresh];[strip setNeedsDisplay:YES];
}
-(void)showLens:(CIImage*)source point:(NSPoint)p{
 if(!zoom)return;
 NSSize size=w.contentView.bounds.size;
 CGFloat W=size.width,H=size.height;
 CGRect area=source.extent;
 CGFloat sx=W/area.size.width,sy=H/area.size.height;
 CGFloat ratio=fill?MAX(sx,sy):MIN(sx,sy);
 CGFloat side=floor(MIN(370,MIN(W*.38,H*.45)));
 CGFloat box=side/zoom;
 CGFloat x0=MAX(0,(W-area.size.width*ratio)/2),y0=MAX(0,(H-area.size.height*ratio)/2);
 if(!NSPointInRect(p,w.contentView.bounds))p=NSMakePoint(W/2,H/2);
 CGFloat x=MAX(x0+box/2,MIN(W-x0-box/2,p.x)),y=MAX(y0+box/2,MIN(H-y0-box/2,p.y));
 CGRect crop=CGRectMake(CGRectGetMidX(area)+(x-W/2-box/2)/ratio,CGRectGetMidY(area)+(y-H/2-box/2)/ratio,box/ratio,box/ratio);
 CGRect region=CGRectIntersection(area,CGRectInset(CGRectIntegral(crop),-6,-6));
 CIImage *part=[source imageByCroppingToRect:region];
 part=[part imageByApplyingTransform:CGAffineTransformMakeTranslation(-region.origin.x,-region.origin.y)];
 int scale=raw?1:3;
 if(!raw)part=enhance(part,noise,scale);
 CGRect out=CGRectMake((crop.origin.x-region.origin.x)*scale,(crop.origin.y-region.origin.y)*scale,crop.size.width*scale,crop.size.height*scale);
 CGImageRef detail=[ctx createCGImage:part fromRect:CGRectIntegral(out)];
 if(!detail)return;
 [CATransaction begin];[CATransaction setDisableActions:YES];
 marker.frame=CGRectMake(x-box/2,y-box/2,box,box);
 lens.frame=CGRectMake(x>W/2?16:W-side-16,H-side-16,side,side);
 lens.contents=(__bridge id)detail;marker.hidden=lens.hidden=NO;
 [CATransaction commit];CGImageRelease(detail);
}
-(void)clicked:(id)sender{[w toggleFullScreen:nil];}
-(void)captureOutput:(AVCaptureOutput*)o didOutputSampleBuffer:(CMSampleBufferRef)b fromConnection:(AVCaptureConnection*)c{
 @autoreleasepool {
 if(closing||o!=activeOutput||!b||!CMSampleBufferIsValid(b)||!CMSampleBufferDataIsReady(b))return;
 CVPixelBufferRef pix=CMSampleBufferGetImageBuffer(b);
 if(!pix||CVPixelBufferGetPixelFormatType(pix)!=kCVPixelFormatType_32BGRA)return;
 double now=CACurrentMediaTime();
 if(!start)start=now;
 count++;
 if(now-start>=2){
 fps=(count-1)/(now-start);count=1;start=now;
 NSString *stat=[NSString stringWithFormat:@"%zux%zu %.1f fps",CVPixelBufferGetWidth(pix),CVPixelBufferGetHeight(pix),fps];
 w.title=[@"Микроскоп  ·  " stringByAppendingString:stat];
 if(++intervals<=6)[[NSUserDefaults standardUserDefaults]setObject:[NSString stringWithFormat:@"%@ %.2fms",stat,cost] forKey:[NSString stringWithFormat:@"maxBuild%d",intervals]];
 }
 CIImage *filtered=nil;
 if(noise && (!raw || left)){
 size_t stride=CVPixelBufferGetBytesPerRow(pix),height=CVPixelBufferGetHeight(pix),width=CVPixelBufferGetWidth(pix);
 NSMutableData *next=[NSMutableData dataWithLength:stride*height];
 if(CVPixelBufferLockBaseAddress(pix,kCVPixelBufferLock_ReadOnly)!=kCVReturnSuccess)return;
 smoothFrame(next.mutableBytes,CVPixelBufferGetBaseAddress(pix),history.length==next.length?history.bytes:NULL,stride,width,height);
 CVPixelBufferUnlockBaseAddress(pix,kCVPixelBufferLock_ReadOnly);
 history=next;
 CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 filtered=[[CIImage imageWithBitmapData:next bytesPerRow:stride size:CGSizeMake(width,height) format:kCIFormatBGRA8 colorSpace:cs] imageByApplyingOrientation:kCGImagePropertyOrientationDown];
 CGColorSpaceRelease(cs);
 }else history=nil;
 if(left || (!showResult && !hud.hidden && count%3==0)){
 if(CVPixelBufferLockBaseAddress(pix,kCVPixelBufferLock_ReadOnly)!=kCVReturnSuccess)return;
 size_t stride=CVPixelBufferGetBytesPerRow(pix); unsigned char *ptr=CVPixelBufferGetBaseAddress(pix);
 double sum=0;int samples=0;
 for(int y=CVPixelBufferGetHeight(pix)/3;y<2*CVPixelBufferGetHeight(pix)/3;y+=2)
 for(int x=CVPixelBufferGetWidth(pix)/3;x<2*CVPixelBufferGetWidth(pix)/3;x+=2){
 unsigned char *p=ptr+y*stride+x*4+1;int dx=p[8]-p[0],dy=p[2*stride]-p[0];sum+=dx*dx+dy*dy;samples++;}
 CVPixelBufferUnlockBaseAddress(pix,kCVPixelBufferLock_ReadOnly);
 score=score>0?0.6*score+0.4*sqrt(sum/(2*samples)):sqrt(sum/(2*samples));peak=MAX(score,peak);
 if(left){
 if(burst){
 if(CVPixelBufferLockBaseAddress(pix,kCVPixelBufferLock_ReadOnly)!=kCVReturnSuccess)return;
 rowBytes=(int)stride;
 [burst addObject:[NSData dataWithBytes:CVPixelBufferGetBaseAddress(pix) length:stride*CVPixelBufferGetHeight(pix)]];
 CVPixelBufferUnlockBaseAddress(pix,kCVPixelBufferLock_ReadOnly);
 hud.stringValue=[NSString stringWithFormat:@"  Макс. · Не двигайте микроскоп · %d/16",17-left];}
 double value=sum/samples;
 if(value>best){
 best=value;cleanShot=filtered;if(burst)anchor=(int)burst.count-1;
 NSData *data;
 if(CVPixelBufferLockBaseAddress(pix,kCVPixelBufferLock_ReadOnly)!=kCVReturnSuccess)return;
 data=[NSData dataWithBytes:CVPixelBufferGetBaseAddress(pix) length:stride*CVPixelBufferGetHeight(pix)];
 CVPixelBufferUnlockBaseAddress(pix,kCVPixelBufferLock_ReadOnly);
 CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 chosen=[CIImage imageWithBitmapData:data bytesPerRow:stride size:CGSizeMake(CVPixelBufferGetWidth(pix),CVPixelBufferGetHeight(pix)) format:kCIFormatBGRA8 colorSpace:rgb];
 chosen=[chosen imageByApplyingOrientation:kCGImagePropertyOrientationDown];
 CGColorSpaceRelease(rgb);}
 if(--left==0){[self savePicture:chosen];chosen=nil;cleanShot=nil;}
 }else hud.stringValue=[NSString stringWithFormat:@"  Центр · %.0f%% от лучшего  ·  %.0f к/с",peak>0?100*score/peak:0,fps];
 }
 CIImage *im=[CIImage imageWithCVPixelBuffer:CMSampleBufferGetImageBuffer(b)];
 im=[im imageByApplyingOrientation:kCGImagePropertyOrientationDown];
 if(zoom)[self showLens:raw?im:(filtered?:im) point:[w.contentView convertPoint:w.mouseLocationOutsideOfEventStream fromView:nil]];
 if(!raw){
 im=filtered?:im;
 im=[im imageByApplyingFilter:@"CILanczosScaleTransform" withInputParameters:@{@"inputScale":@2,@"inputAspectRatio":@1}];
 im=[im imageByApplyingFilter:@"CISharpenLuminance" withInputParameters:@{@"inputSharpness":@0.52,@"inputRadius":@2.0}];
 }
 CGImageRef frame=[ctx createCGImage:im fromRect:im.extent];
 if(!frame)return;
 [CATransaction begin];[CATransaction setDisableActions:YES];preview.contents=(__bridge id)frame;[CATransaction commit];CGImageRelease(frame);
 cost=0.9*cost+100*(CACurrentMediaTime()-now);if(!label.hidden){label.hidden=YES;w.title=@"Микроскоп  ·  640 × 480";
 [[NSUserDefaults standardUserDefaults]setDouble:NSDate.date.timeIntervalSince1970 forKey:@"firstRendered"];
 if(!(w.styleMask&NSWindowStyleMaskFullScreen))[w toggleFullScreen:nil];}
 }}
-(void)check {
 if(closing)return;
 if(session.running && ((AVCaptureDeviceInput*)session.inputs.firstObject).device.connected){
 return;
 }
 if(session||preview||activeOutput)[self stopVideo];hud.hidden=YES;
 label.hidden=NO;label.stringValue=@"Подключите USB-микроскоп";w.title=@"Микроскоп";
 for(AVCaptureDevice*d in [AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:@[AVCaptureDeviceTypeExternal] mediaType:AVMediaTypeVideo position:AVCaptureDevicePositionUnspecified].devices){
 if(!d.connected)continue;
 if(![d.uniqueID.lowercaseString hasSuffix:@"05e3f12a"] && ![d.modelID containsString:@"VendorID_1507 ProductID_61738"]) continue;
 label.stringValue=@"Ожидание видео с микроскопа…";
 NSError *err=nil;
 AVCaptureDeviceInput *input=[AVCaptureDeviceInput deviceInputWithDevice:d error:&err];
 if(!input){label.stringValue=err.localizedDescription;return;}
 session=[AVCaptureSession new]; if(![session canAddInput:input])return;
 [session addInput:input];
 if([session canSetSessionPreset:AVCaptureSessionPresetHigh]) session.sessionPreset=AVCaptureSessionPresetHigh;
 AVCaptureVideoDataOutput *out=[AVCaptureVideoDataOutput new]; out.alwaysDiscardsLateVideoFrames=YES;out.videoSettings=@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA)};
 if(![session canAddOutput:out])return; [session addOutput:out]; activeOutput=out; [out setSampleBufferDelegate:self queue:dispatch_get_main_queue()];
 preview=[CALayer layer];preview.contentsGravity=fill?kCAGravityResizeAspectFill:kCAGravityResizeAspect;
 w.contentView.layer.masksToBounds=YES;
 preview.frame=w.contentView.bounds;preview.autoresizingMask=kCALayerWidthSizable|kCALayerHeightSizable;
 if([d lockForConfiguration:nil]){
 for(AVFrameRateRange *r in d.activeFormat.videoSupportedFrameRateRanges)if(r.maxFrameRate>=29.9){d.activeVideoMinFrameDuration=r.minFrameDuration;d.activeVideoMaxFrameDuration=r.minFrameDuration;break;}
 [d unlockForConfiguration];}
 [w.contentView.layer insertSublayer:preview atIndex:0];[session startRunning];return;
 }
}
@end
int main(){@autoreleasepool{NSApplication*a=NSApplication.sharedApplication;__attribute__((objc_precise_lifetime)) Scope*s=[Scope new];a.delegate=s;[a setActivationPolicy:NSApplicationActivationPolicyRegular];[a run];}return 0;}
