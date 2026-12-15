TARGET := iphone:clang:latest:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

# Dùng LIBRARY (không phải TWEAK) để không phụ thuộc Substrate -> chạy được khi sideload
LIBRARY_NAME = FBQuickTweak
FBQuickTweak_FILES = Tweak.m
FBQuickTweak_CFLAGS = -fobjc-arc
FBQuickTweak_FRAMEWORKS = UIKit Foundation

include $(THEOS_MAKE_PATH)/library.mk
