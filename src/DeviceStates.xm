#include <notify.h>
#import "DeviceStates.h"
#import "Frame.h"
#import "Utils.h"

@implementation DeviceStates

+ (DeviceStates *)shared {
    static DeviceStates *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DeviceStates alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;

    _asleep = false;
    _inApp = false;
    _onLockscreen = true;
    _controlCenterVisible = false;

    static int notifyToken = 0;
    __weak DeviceStates *weakSelf = self;
    notify_register_dispatch("com.apple.springboard.hasBlankedScreen",
                             &notifyToken,
                             dispatch_get_main_queue(),
                             ^(int token) {
                                 uint64_t state = 0;
                                 notify_get_state(token, &state);
                                 weakSelf.asleep = (state != 0);
                             });
    return self;
}

- (void)syncPlayback {
    frame_run_on_main(^{
        Frame *frame = FRAME;
        if (!frame.enabled || self->_asleep || self->_controlCenterVisible) {
            [frame pause];
            return;
        }
        if (self->_onLockscreen) {
            [frame pauseHomescreen];
            [frame playLockscreen];
        } else if (!self->_inApp || !frame.pauseInApps) {
            [frame pauseLockscreen];
            [frame playHomescreen];
        } else {
            [frame pause];
        }
    });
}

- (void)setAsleep:(bool)flag {
    frame_run_on_main(^{
        if (flag == self->_asleep) return;
        self->_asleep = flag;
        [self syncPlayback];
    });
}

- (void)setInApp:(bool)flag {
    frame_run_on_main(^{
        if (flag == self->_inApp) return;
        self->_inApp = flag;
        [self syncPlayback];
    });
}

- (void)setOnLockscreen:(bool)flag {
    frame_run_on_main(^{
        if (flag == self->_onLockscreen) return;
        self->_onLockscreen = flag;
        [self syncPlayback];
    });
}

- (void)setControlCenterVisible:(bool)flag {
    frame_run_on_main(^{
        if (flag == self->_controlCenterVisible) return;
        self->_controlCenterVisible = flag;
        [self syncPlayback];
    });
}

@end
