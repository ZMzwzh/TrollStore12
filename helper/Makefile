TARGET := iphone:clang:latest:12.0
ARCHS := arm64

include $(THEOS)/makefiles/common.mk

TOOL_NAME = trollstore12d
trollstore12d_FILES = main.m
trollstore12d_FRAMEWORKS = Foundation
trollstore12d_CFLAGS = -fobjc-arc -O2 -Wno-deprecated-declarations
trollstore12d_CODESIGN_FLAGS = -S$(abspath trollstore12d.entitlements)
trollstore12d_INSTALL_PATH = /usr/libexec

include $(THEOS_MAKE_PATH)/tool.mk
