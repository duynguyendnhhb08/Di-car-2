export THEOS_PACKAGE_SCHEME = rootless
export ARCHS = arm64
export TARGET = iphone:clang:latest:15.0

INSTALL_TARGET_PROCESSES = SpringBoard CarPlayApp

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CarDeck

CarDeck_FILES = \
	src/Tweak.xm \
	src/CDPreferences.m \
	src/CDTelexEngine.m \
	src/CDWelcomeOverlay.m \
	src/CDNightModeOverlay.m \
	src/CDQuickMenuView.m \
	src/CDVietnameseKeyboard.m \
	src/CDCarPlayPortal.m \
	src/CDCarPlayManager.m

CarDeck_CFLAGS = -fobjc-arc -Isrc -Wno-deprecated-declarations -Wno-unused-variable -Wno-objc-protocol-method-implementation
CarDeck_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore AVFoundation
CarDeck_WEAK_FRAMEWORKS = CarPlay

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += cardeckprefs
include $(THEOS_MAKE_PATH)/aggregate.mk
