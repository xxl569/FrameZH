#import <objc/runtime.h>
#import "Frame.h"
#import "SpringBoard.h"
#import "DeviceStates.h"
#import "Globals.h"
#import "Utils.h"
#import "AVPlayerLayer+Listen.h"

#define KVC_OBSERVE(keyPath) [bundleDefaults addObserver:self forKeyPath:keyPath options:NSKeyValueObservingOptionNew context:nil]
#define POST_PLAYER_CHANGED(dict) [NSNotificationCenter.defaultCenter postNotificationName:@"PlayerChanged" object:nil userInfo:dict]

static char kFrameLooperAssocKey;

static BOOL frame_isValidVideoFile(NSString *path) {
    if (![path isKindOfClass:[NSString class]] || path.length == 0) {
        return NO;
    }
    BOOL isDir = NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:path isDirectory:&isDir] || isDir) {
        return NO;
    }
    NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
    return [attrs fileSize] > 0;
}

static void frame_releaseLoopedPlayer(AVQueuePlayer * __strong *playerPtr) {
    if (!playerPtr || !*playerPtr) return;
    AVQueuePlayer *player = *playerPtr;
    AVPlayerLooper *looper = objc_getAssociatedObject(player, &kFrameLooperAssocKey);
    if (looper) {
        [looper disableLooping];
        objc_setAssociatedObject(player, &kFrameLooperAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [player pause];
    [player removeAllItems];
    *playerPtr = nil;
}

@implementation Frame

+ (Frame *)shared {
    static Frame *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once_on_main_thread(&onceToken, ^{
        shared = [[Frame alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;

    bundleDefaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.Zerui.framepreferences"];
    [bundleDefaults registerDefaults:@{
        @"isEnabled": @YES,
        @"disableOnLPM": @YES,
        @"lockscreen/isMuted": @YES,
        @"homescreen/isMuted": @YES,
        @"both/isMuted": @YES,
        @"pauseInApps": @YES,
        @"fixBlur": @NO
    }];

    disableOnLPM = [bundleDefaults boolForKey:@"disableOnLPM"];
    _pauseInApps = [bundleDefaults boolForKey:@"pauseInApps"];
    _fixBlur = [bundleDefaults boolForKey:@"fixBlur"];

    KVC_OBSERVE(@"isEnabled");
    KVC_OBSERVE(@"disableOnLPM");
    KVC_OBSERVE(@"pauseInApps");
    KVC_OBSERVE(@"fixBlur");

    _enabled = [self isTweakEnabled];
    [NSNotificationCenter.defaultCenter postNotificationName:@"FrameDockTransparencyChanged" object:nil];

    __weak Frame *weakSelf = self;
    [NSNotificationCenter.defaultCenter addObserverForName:NSProcessInfoPowerStateDidChangeNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *notification) {
        __strong Frame *strongSelf = weakSelf;
        if (!strongSelf || !strongSelf->disableOnLPM) return;
        strongSelf.enabled = [strongSelf isTweakEnabled];
    }];

    // 异步延后首帧播放器加载，避免在视图初始化阶段阻塞 SpringBoard 主线程。
    if (_enabled) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong Frame *strongSelf = weakSelf;
            if (strongSelf && strongSelf.enabled) {
                [strongSelf reloadPlayers];
            }
        });
    }

    return self;
}

- (bool)isTweakEnabled {
    bool enabled = [bundleDefaults boolForKey:@"isEnabled"];
    if (disableOnLPM) {
        enabled = enabled && !NSProcessInfo.processInfo.isLowPowerModeEnabled;
    }
    return enabled;
}

- (bool)shouldHideDockBackground {
    return _enabled && _fixBlur;
}

- (AVQueuePlayer *)createLoopedPlayerWithPath:(NSString *)videoPath {
    if (!frame_isValidVideoFile(videoPath)) {
        return nil;
    }
    NSURL *videoURL = [NSURL fileURLWithPath:videoPath];
    if (!videoURL) return nil;

    AVQueuePlayer *player = [[AVQueuePlayer alloc] init];
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:videoURL];
    if (!player || !item) return nil;

    // 强制静音与禁用外接投屏，彻底避免与系统音频会话、电话和媒体应用冲突。
    player.muted = YES;
    player.volume = 0.0f;
    player.allowsExternalPlayback = NO;
    player.preventsDisplaySleepDuringVideoPlayback = NO;

    AVPlayerLooper *looper = [AVPlayerLooper playerLooperWithPlayer:player templateItem:item];
    if (looper) {
        objc_setAssociatedObject(player, &kFrameLooperAssocKey, looper, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return player;
}

- (void)reloadPlayers {
    frame_run_on_main(^{
        if (!self.enabled) {
            [self destroyPlayers];
            return;
        }

        [self destroyPlayers];

        NSString *sharedVideoPath = [self->bundleDefaults stringForKey:@"both/videoPath"];
        if (frame_isValidVideoFile(sharedVideoPath)) {
            self->sharedPlayer = [self createLoopedPlayerWithPath:sharedVideoPath];
            if (self->sharedPlayer) {
                POST_PLAYER_CHANGED((@{ @"screen": kBothscreens, @"player": self->sharedPlayer }));
            }
        } else {
            NSString *lockscreenVideoPath = [self->bundleDefaults stringForKey:@"lockscreen/videoPath"];
            if (frame_isValidVideoFile(lockscreenVideoPath)) {
                self->lockscreenPlayer = [self createLoopedPlayerWithPath:lockscreenVideoPath];
                if (self->lockscreenPlayer) {
                    POST_PLAYER_CHANGED((@{ @"screen": kLockscreen, @"player": self->lockscreenPlayer }));
                }
            }

            NSString *homescreenVideoPath = [self->bundleDefaults stringForKey:@"homescreen/videoPath"];
            if (frame_isValidVideoFile(homescreenVideoPath)) {
                self->homescreenPlayer = [self createLoopedPlayerWithPath:homescreenVideoPath];
                if (self->homescreenPlayer) {
                    POST_PLAYER_CHANGED((@{ @"screen": kHomescreen, @"player": self->homescreenPlayer }));
                }
            }
        }

        [[DeviceStates shared] syncPlayback];
    });
}

- (void)destroyPlayers {
    frame_run_on_main(^{
        frame_releaseLoopedPlayer(&self->sharedPlayer);
        frame_releaseLoopedPlayer(&self->lockscreenPlayer);
        frame_releaseLoopedPlayer(&self->homescreenPlayer);
        POST_PLAYER_CHANGED((@{ @"screen": kBothscreens }));
    });
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    id newVal = change[NSKeyValueChangeNewKey];
    if (!newVal || newVal == [NSNull null] || ![newVal respondsToSelector:@selector(boolValue)]) {
        return;
    }
    bool boolVal = [newVal boolValue];

    frame_run_on_main(^{
        if ([keyPath isEqualToString:@"isEnabled"]) {
            self.enabled = [self isTweakEnabled];
        } else if ([keyPath isEqualToString:@"disableOnLPM"]) {
            self->disableOnLPM = boolVal;
            self.enabled = [self isTweakEnabled];
        } else if ([keyPath isEqualToString:@"pauseInApps"]) {
            self.pauseInApps = boolVal;
        } else if ([keyPath isEqualToString:@"fixBlur"]) {
            self.fixBlur = boolVal;
        }
    });
}

- (void)setFixBlur:(bool)flag {
    frame_run_on_main(^{
        if (flag == self->_fixBlur) return;
        self->_fixBlur = flag;
        [NSNotificationCenter.defaultCenter postNotificationName:@"FrameDockTransparencyChanged" object:nil];
    });
}

- (void)setPauseInApps:(bool)flag {
    frame_run_on_main(^{
        self->_pauseInApps = flag;
        [[DeviceStates shared] syncPlayback];
    });
}

- (void)setEnabled:(bool)flag {
    frame_run_on_main(^{
        if (flag == self->_enabled) return;
        self->_enabled = flag;
        if (self->_enabled) {
            [self reloadPlayers];
        } else {
            [self destroyPlayers];
        }
        [NSNotificationCenter.defaultCenter postNotificationName:@"FrameDockTransparencyChanged" object:nil];
    });
}

- (AVPlayerLayer *)addInView:(UIView *)superview isLockscreen:(bool)isLockscreen {
    if (!superview) return nil;

    AVPlayer *player = sharedPlayer != nil ? sharedPlayer : (isLockscreen ? lockscreenPlayer : homescreenPlayer);
    AVPlayerLayer *playerLayer = [AVPlayerLayer playerLayerWithPlayer:player];
    playerLayer.screen = isLockscreen ? kLockscreen : kHomescreen;
    playerLayer.hidden = (player == nil);
    playerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;

    // 仅在 iOS 15 及以下的原生 SBFWallpaperView 上隐藏原始静态壁纸 contentView，
    // 绝不隐藏 iOS 16+ 控制器视图（如 SBIconController/CSCoverSheetViewController）。
    Class wpCls = objc_getClass("SBFWallpaperView");
    if (wpCls && [superview isKindOfClass:wpCls] && [superview respondsToSelector:@selector(contentView)]) {
        UIView *origWP = [(SBFWallpaperView *)superview contentView];
        if (origWP) {
            [playerLayer frame_setOriginalWallpaperView:origWP];
            origWP.hidden = (player != nil);
        }
    }

    [playerLayer listenForPlayerChangedNotification];
    playerLayer.frame = superview.bounds;
    [superview.layer insertSublayer:playerLayer atIndex:0];

    return playerLayer;
}

- (void)playLockscreen {
    frame_run_on_main(^{
        if (!self.enabled || IS_ASLEEP || IS_CC_VISIBLE) return;
        if (self->sharedPlayer) {
            self->sharedPlayer.muted = YES;
            [self->sharedPlayer play];
        } else if (self->lockscreenPlayer) {
            self->lockscreenPlayer.muted = YES;
            [self->lockscreenPlayer play];
        }
    });
}

- (void)playHomescreen {
    frame_run_on_main(^{
        if (!self.enabled || IS_ASLEEP || IS_CC_VISIBLE) return;
        if (self->sharedPlayer) {
            self->sharedPlayer.muted = YES;
            [self->sharedPlayer play];
        } else if (self->homescreenPlayer) {
            self->homescreenPlayer.muted = YES;
            [self->homescreenPlayer play];
        }
    });
}

- (void)pauseLockscreen {
    frame_run_on_main(^{
        [self->lockscreenPlayer pause];
    });
}

- (void)pauseHomescreen {
    frame_run_on_main(^{
        [self->homescreenPlayer pause];
    });
}

- (void)pauseSharedPlayer {
    frame_run_on_main(^{
        [self->sharedPlayer pause];
    });
}

- (void)pause {
    frame_run_on_main(^{
        [self->sharedPlayer pause];
        [self->lockscreenPlayer pause];
        [self->homescreenPlayer pause];
    });
}

@end
