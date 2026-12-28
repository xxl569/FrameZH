#import "AVPlayerLayer+Listen.h"
#import "Globals.h"
#import "Utils.h"
#import <objc/runtime.h>

static char kFrameScreenKey;
static char kFrameOriginalWPBoxKey;

@interface FrameWeakViewBox : NSObject
@property (nonatomic, weak) UIView *view;
@end

@implementation FrameWeakViewBox
@end

@implementation AVPlayerLayer (FrameSafeListen)

- (NSString *)getScreen {
    return objc_getAssociatedObject(self, &kFrameScreenKey);
}

- (void)setScreen:(NSString *)screen {
    objc_setAssociatedObject(self, &kFrameScreenKey, screen, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

- (void)frame_setOriginalWallpaperView:(UIView *)view {
    if (!view) {
        objc_setAssociatedObject(self, &kFrameOriginalWPBoxKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    FrameWeakViewBox *box = [[FrameWeakViewBox alloc] init];
    box.view = view;
    objc_setAssociatedObject(self, &kFrameOriginalWPBoxKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)listenForPlayerChangedNotification {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center removeObserver:self name:@"PlayerChanged" object:nil];
    [center addObserver:self
               selector:@selector(frame_handlePlayerChanged:)
                   name:@"PlayerChanged"
                 object:nil];
}

- (void)frame_handlePlayerChanged:(NSNotification *)notification {
    NSDictionary *info = notification.userInfo;
    NSString *screen = info[@"screen"];
    if (![screen isEqualToString:kBothscreens] && ![screen isEqualToString:self.screen]) {
        return;
    }

    AVPlayer *newPlayer = info[@"player"];
    if (newPlayer && ![newPlayer isKindOfClass:[AVPlayer class]]) {
        newPlayer = nil;
    }

    frame_run_on_main(^{
        self.hidden = (newPlayer == nil);
        FrameWeakViewBox *box = objc_getAssociatedObject(self, &kFrameOriginalWPBoxKey);
        UIView *originalWPView = box.view;
        if (originalWPView) {
            originalWPView.hidden = (newPlayer != nil);
        }
        self.player = newPlayer;
    });
}

@end
