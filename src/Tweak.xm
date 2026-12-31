#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <substrate.h>
#import "SpringBoard.h"
#import "Globals.h"
#import "Frame.h"
#import "Utils.h"
#import "DeviceStates.h"

static char kFramePlayerLayerKey;
static char kFrameDockObservedKey;

@interface SBDockView : UIView
- (UIView *)backgroundView;
@end

static UIView *frame_dockBackgroundView(id dockView) {
    if (!dockView) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(dockView), "_backgroundView");
    if (iv) {
        id v = object_getIvar(dockView, iv);
        if ([v isKindOfClass:[UIView class]]) {
            return (UIView *)v;
        }
    }
    if ([dockView respondsToSelector:@selector(backgroundView)]) {
        id v = [dockView performSelector:@selector(backgroundView)];
        if ([v isKindOfClass:[UIView class]]) {
            return (UIView *)v;
        }
    }
    return nil;
}

static void frame_applyDockTransparency(id dockView) {
    if (!dockView || ![NSThread isMainThread]) return;
    UIView *bg = frame_dockBackgroundView(dockView);
    if (!bg) return;
    bool hide = [FRAME shouldHideDockBackground];
    bg.hidden = hide;
    bg.alpha = hide ? 0.0 : 1.0;
}

static inline NSInteger frame_osMajorVersion(void) {
    static NSInteger major = 0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        major = [[NSProcessInfo processInfo] operatingSystemVersion].majorVersion;
    });
    return major;
}

static inline BOOL frame_isModernIOS(void) {
    return frame_osMajorVersion() >= 16;
}

static void setupWallpaperPlayer(UIView *containerView, bool isLockscreenView) {
    if (!containerView || ![NSThread isMainThread]) return;

    AVPlayerLayer *playerLayer = (AVPlayerLayer *)objc_getAssociatedObject(containerView, &kFramePlayerLayerKey);
    if (!playerLayer) {
        playerLayer = [FRAME addInView:containerView isLockscreen:isLockscreenView];
        if (playerLayer) {
            objc_setAssociatedObject(containerView, &kFramePlayerLayerKey, playerLayer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } else {
        if (playerLayer.superlayer != containerView.layer) {
            [containerView.layer insertSublayer:playerLayer atIndex:0];
        }
        playerLayer.frame = containerView.bounds;
    }
}

static void adjustWallpaperPlayer(UIView *containerView) {
    if (!containerView || ![NSThread isMainThread]) return;

    AVPlayerLayer *playerLayer = (AVPlayerLayer *)objc_getAssociatedObject(containerView, &kFramePlayerLayerKey);
    if (!playerLayer) return;

    if (playerLayer.superlayer != containerView.layer) {
        [containerView.layer insertSublayer:playerLayer atIndex:0];
    }
    if (!CGRectEqualToRect(playerLayer.frame, containerView.bounds)) {
        playerLayer.frame = containerView.bounds;
    }
}

#pragma mark - Common Hooks (iOS 15 & iOS 16+)

%group Common

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    // 启动完成后异步初始化状态机与播放器，彻底规避 dyld 启动期 watchdog 超时卡死。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [DeviceStates shared];
        [Frame shared];
    });
}

- (void)frontDisplayDidChange:(id)newDisplay {
    %orig;
    IS_IN_APP = (newDisplay != nil);
}

%end

%hook SBAssistantRootViewController

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    [[DeviceStates shared] syncPlayback];
}

%end

%hook SBLayoutStateTransitionContext

- (id)initWithWorkspaceTransaction:(id)arg1 {
    SBLayoutStateTransitionContext *s = %orig;
    if (!s) return nil;

    if ([s respondsToSelector:@selector(fromLayoutState)] && [s respondsToSelector:@selector(toLayoutState)]) {
        SBLayoutState *from = s.fromLayoutState;
        SBLayoutState *to = s.toLayoutState;
        BOOL fromHasElements = (from && [from respondsToSelector:@selector(elements)] && from.elements != nil);
        BOOL toHasNoElements = (!to || ([to respondsToSelector:@selector(elements)] && to.elements == nil));
        if (fromHasElements && toHasNoElements) {
            IS_IN_APP = false;
        }
    }
    return s;
}

%end

%hook CSCoverSheetViewController

- (void)viewDidLoad {
    %orig;
    if (frame_isModernIOS() && self.view) {
        setupWallpaperPlayer(self.view, true);
    }
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (frame_isModernIOS() && self.view) {
        adjustWallpaperPlayer(self.view);
    }
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (frame_isModernIOS() && self.view) {
        setupWallpaperPlayer(self.view, true);
    }
    IS_ON_LOCKSCREEN = true;
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    [FRAME pauseHomescreen];
}

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    if (!IS_ASLEEP && !IS_CC_VISIBLE && (!FRAME.pauseInApps || !IS_IN_APP)) {
        [FRAME playHomescreen];
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    IS_ON_LOCKSCREEN = false;
}

%end

%hook CCUIModularControlCenterOverlayViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    IS_CC_VISIBLE = true;
}

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    IS_CC_VISIBLE = false;
}

%end

%hook SBDockView

%new
- (void)frame_syncDockBackground {
    frame_run_on_main(^{
        frame_applyDockTransparency(self);
    });
}

- (void)didMoveToWindow {
    %orig;
    if (!objc_getAssociatedObject(self, &kFrameDockObservedKey)) {
        objc_setAssociatedObject(self, &kFrameDockObservedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(frame_syncDockBackground)
                                                   name:@"FrameDockTransparencyChanged"
                                                 object:nil];
    }
    frame_applyDockTransparency(self);
}

- (void)layoutSubviews {
    %orig;
    frame_applyDockTransparency(self);
}

- (void)setBackgroundAlpha:(double)alpha {
    if ([FRAME shouldHideDockBackground]) {
        %orig(0.0);
        frame_applyDockTransparency(self);
        return;
    }
    %orig(alpha);
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self name:@"FrameDockTransparencyChanged" object:nil];
    %orig;
}

%end

%end

#pragma mark - iOS 15 Native Wallpaper Hooks

%group LegacyWallpaper

%hook SBWallpaperController

+ (id)sharedInstance {
    SBWallpaperController *ctr = %orig;
    if (!ctr || ![NSThread isMainThread]) return ctr;

    SBFWallpaperView *ls = nil, *hs = nil, *both = nil;
    id vc = nil;
    Ivar vcIvar = class_getInstanceVariable(object_getClass((id)ctr), "_wallpaperViewController");
    if (vcIvar) {
        vc = object_getIvar(ctr, vcIvar);
    }
    id target = vc ?: ctr;
    if ([target respondsToSelector:@selector(lockscreenWallpaperView)]) {
        ls = [target performSelector:@selector(lockscreenWallpaperView)];
    }
    if ([target respondsToSelector:@selector(homescreenWallpaperView)]) {
        hs = [target performSelector:@selector(homescreenWallpaperView)];
    }
    if ([target respondsToSelector:@selector(sharedWallpaperView)]) {
        both = [target performSelector:@selector(sharedWallpaperView)];
    }

    if (ls != nil && hs != nil) {
        setupWallpaperPlayer(ls, true);
        setupWallpaperPlayer(hs, false);
    } else if (both != nil) {
        setupWallpaperPlayer(both, false);
    }
    return ctr;
}

%end

%hook SBFWallpaperView

- (void)willMoveToWindow:(UIWindow *)window {
    %orig;
    Class csWinCls = %c(SBCoverSheetWindow);
    if (window && csWinCls && [window isKindOfClass:csWinCls]) {
        setupWallpaperPlayer(self, true);
    }
}

- (void)layoutSubviews {
    %orig;
    Class csWinCls = %c(SBCoverSheetWindow);
    if (!self.window || !csWinCls || ![self.window isKindOfClass:csWinCls]) return;

    AVPlayerLayer *playerLayer = objc_getAssociatedObject(self, &kFramePlayerLayerKey);
    if (!playerLayer) return;

    if (playerLayer.superlayer != self.layer) {
        [self.layer insertSublayer:playerLayer atIndex:0];
    }
    if (!CGRectEqualToRect(playerLayer.frame, self.bounds)) {
        playerLayer.frame = self.bounds;
    }
}

%end

%end

#pragma mark - iOS 16 Safe HomeScreen Fallback Hooks

%group ModernHome16

%hook SBIconController

- (void)viewDidLoad {
    %orig;
    if (self.view) {
        setupWallpaperPlayer(self.view, false);
    }
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (self.view) {
        adjustWallpaperPlayer(self.view);
    }
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (self.view) {
        setupWallpaperPlayer(self.view, false);
    }
}

%end

%end

#pragma mark - iOS 17+ Safe HomeScreen Fallback Hooks

%group ModernHome17

%hook SBHomeScreenViewController

- (void)viewDidLoad {
    %orig;
    if (self.view) {
        setupWallpaperPlayer(self.view, false);
    }
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (self.view) {
        adjustWallpaperPlayer(self.view);
    }
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (self.view) {
        setupWallpaperPlayer(self.view, false);
    }
}

%end

%end

static void videoChangedCallback(CFNotificationCenterRef center,
                                 void *observer,
                                 CFStringRef name,
                                 void const *object,
                                 CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [FRAME reloadPlayers];
    });
}

%ctor {
    %init(Common);

    NSInteger major = frame_osMajorVersion();
    if (major <= 15) {
        %init(LegacyWallpaper);
    } else if (major == 16) {
        %init(ModernHome16);
    } else {
        %init(ModernHome17);
    }

    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(center,
                                    NULL,
                                    videoChangedCallback,
                                    CFSTR("com.zx02.frame.videoChanged"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
}
