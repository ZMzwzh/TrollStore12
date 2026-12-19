export TARGET = iphone:clang:latest:12.0
export ARCHS = arm64

SUBPROJECTS += app

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
