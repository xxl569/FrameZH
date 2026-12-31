#import <AVFoundation/AVFoundation.h>
#import "SpringBoard.h"

#define FRAME [Frame shared]

@interface Frame : NSObject {
    NSUserDefaults *bundleDefaults;

    AVQueuePlayer *sharedPlayer;
    AVQueuePlayer *lockscreenPlayer;
    AVQueuePlayer *homescreenPlayer;

    bool disableOnLPM;
}

@property (setter=setPauseInApps:, nonatomic) bool pauseInApps;
@property (setter=setEnabled:, nonatomic) bool enabled;
@property (setter=setFixBlur:, nonatomic) bool fixBlur;

+ (Frame *)shared;
- (instancetype)init;
- (bool)isTweakEnabled;
- (bool)shouldHideDockBackground;
- (void)destroyPlayers;
- (void)reloadPlayers;
- (AVPlayerLayer *)addInView:(UIView *)superview isLockscreen:(bool)isLockscreen;
- (void)playHomescreen;
- (void)playLockscreen;
- (void)pauseLockscreen;
- (void)pauseHomescreen;
- (void)pauseSharedPlayer;
- (void)pause;

@end
