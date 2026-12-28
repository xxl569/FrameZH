ARCHS = arm64 arm64e
TARGET = iphone:clang:16.5:15.0
THEOS_PACKAGE_SCHEME ?= roothide

include $(THEOS)/makefiles/common.mk

TOOL_NAME = framecli
framecli_INSTALL_PATH = /usr/local/bin
framecli_FRAMEWORKS = Foundation
framecli_FILES = main.m
framecli_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-error

include $(THEOS_MAKE_PATH)/tool.mk
