#import <UIKit/UIKit.h>

@interface SBIconController : UIViewController
@end

@interface DeviceStates : NSObject
@property (setter=setAsleep:, nonatomic) bool asleep;
@property (setter=setInApp:, nonatomic) bool inApp;
@property (setter=setOnLockscreen:, nonatomic) bool onLockscreen;
@property (setter=setControlCenterVisible:, nonatomic) bool controlCenterVisible;

+ (DeviceStates *)shared;
- (void)syncPlayback;
@end

#define IS_ASLEEP [DeviceStates shared].asleep
#define IS_IN_APP [DeviceStates shared].inApp
#define IS_ON_LOCKSCREEN [DeviceStates shared].onLockscreen
#define IS_CC_VISIBLE [DeviceStates shared].controlCenterVisible
