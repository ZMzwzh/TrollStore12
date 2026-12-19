TARGET := iphone:clang:latest:12.0
ARCHS := arm64

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = TweakSettings
TweakSettings_FILES = $(wildcard *.m)
TweakSettings_FRAMEWORKS = UIKit Foundation CoreGraphics
TweakSettings_CFLAGS = -fobjc-arc -O2 -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/application.mk
