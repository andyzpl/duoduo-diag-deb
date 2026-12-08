TARGET := iphone:clang:16.5:13.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = AMStation

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DuoduoDiag
DuoduoDiag_FILES = DDSettings.xm DDFeatures.xm DDMenu.m DDStay.xm DDHomeEdit.xm
DuoduoDiag_CCFLAGS = -std=c++11
DuoduoDiag_USE_MODULES = 0
DuoduoDiag_FRAMEWORKS = UIKit CoreGraphics Security Foundation
DuoduoDiag_CFLAGS = -fobjc-arc -Wno-unused-parameter
DuoduoDiag_LDFLAGS = -fuse-ld=lld

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 AMStation 2>/dev/null || true"
