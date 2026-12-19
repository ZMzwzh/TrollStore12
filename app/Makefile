TARGET := iphone:clang:latest:12.0
ARCHS := arm64

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = TrollStore12
TrollStore12_BUNDLE_NAME = TrollStore
TrollStore12_FILES = $(wildcard *.m)
TrollStore12_FRAMEWORKS = UIKit Foundation CoreGraphics
TrollStore12_LIBRARIES = z
TrollStore12_CFLAGS = -fobjc-arc -O2 -Wno-deprecated-declarations
TrollStore12_CODESIGN_FLAGS = -S$(abspath TrollStore12.entitlements)

include $(THEOS_MAKE_PATH)/application.mk
