ARCHS = arm64 arm64e
TARGET = iphone:clang:16.5:15.0
THEOS_PACKAGE_SCHEME ?= roothide
FINALPACKAGE = 1
DEBUG = 0

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = frame
frame_FILES = $(wildcard ./src/*.m) $(wildcard ./src/*.mm) $(wildcard ./src/*.xm)
frame_FRAMEWORKS = Foundation UIKit AVFoundation QuartzCore
frame_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-error
frame_CCFLAGS = -std=c++14

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += framecli frameappzh
include $(THEOS_MAKE_PATH)/aggregate.mk
