ARCHS = arm64
TARGET = iphone:clang:latest:15.1
INSTALL_TARGET_PROCESSES = YouTubeMusic
ifeq ($(ROOTLESS),1)
THEOS_PACKAGE_SCHEME = rootless
endif
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = MaxMusicPresence
MaxMusicPresence_FILES = Presence.m DirectSDK.mm
MaxMusicPresence_CCFLAGS = -std=c++17
MaxMusicPresence_LDFLAGS = -Wl,-rpath,/usr/lib/swift
MaxMusicPresence_CFLAGS = -fobjc-arc
MaxMusicPresence_FRAMEWORKS = Foundation UIKit MediaPlayer Security
include $(THEOS_MAKE_PATH)/tweak.mk
