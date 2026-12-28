#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

@interface AVPlayerLayer (FrameSafeListen)
@property (getter=getScreen, setter=setScreen:, nonatomic) NSString *screen;
- (void)frame_setOriginalWallpaperView:(UIView *)view;
- (void)listenForPlayerChangedNotification;
@end
