export THEOS_PACKAGE_SCHEME = rootless
export ARCHS = arm64
export TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = CarDeckPrefs

CarDeckPrefs_FILES = \
	CDPrefsRootListController.m \
	CDAppListController.m \
	CDYouTubePresetsController.m \
	CDPrefsStorage.m

CarDeckPrefs_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
CarDeckPrefs_PRIVATE_FRAMEWORKS = Preferences
CarDeckPrefs_INSTALL_PATH = /Library/PreferenceBundles
CarDeckPrefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)$(THEOS_PACKAGE_INSTALL_PREFIX)/Library/PreferenceLoader/Preferences/CarDeckPrefs.plist$(ECHO_END)
