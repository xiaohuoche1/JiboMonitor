TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

PACKAGE_FORMAT := deb
THEOS_PACKAGE_USE_DM := 1
THEOS_PACKAGE_COMPRESSION_FORMAT := gzip

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME := JiboMonitor

JiboMonitor_FILES := \
    JiboMonitor/main.m \
    JiboMonitor/JMModel.m \
    JiboMonitor/JMCollector.m \
    JiboMonitor/JMInventory.m \
    JiboMonitor/JMAudit.m \
    JiboMonitor/UI/JMTheme.m \
    JiboMonitor/UI/JMAppCell.m \
    JiboMonitor/UI/JMOverviewVC.m \
    JiboMonitor/UI/JMAppsVC.m \
    JiboMonitor/UI/JMTweaksScanVC.m \
    JiboMonitor/UI/JMProtectVC.m

JiboMonitor_FRAMEWORKS := UIKit Foundation CoreGraphics QuartzCore
JiboMonitor_LIBRARIES := sqlite3
JiboMonitor_RESOURCE_FILES := $(wildcard $(THEOS_PROJECT_DIR)/JiboMonitor/AppIcon*.png)

# include/ 放 libproc.h 等公共 SDK 缺失的兼容头
JiboMonitor_CFLAGS := -fobjc-arc \
    -I$(THEOS_PROJECT_DIR)/include \
    -I$(THEOS_PROJECT_DIR)/JiboMonitor \
    -I$(THEOS_PROJECT_DIR)/JiboMonitor/UI \
    -Wno-deprecated-declarations -Wno-unused-variable \
    -Wno-unused-function -Wno-nullability-completeness -Wno-unused-parameter

JiboMonitor_CODESIGN_FLAGS := -S$(THEOS_PROJECT_DIR)/JiboMonitor/JiboMonitor.entitlements
JiboMonitor_INSTALL_PATH := /Applications

include $(THEOS_MAKE_PATH)/application.mk

TOOL_NAME := jmctl
jmctl_FILES := jmctl/main.c
jmctl_INSTALL_PATH := /usr/bin
jmctl_CFLAGS := -O2 -I$(THEOS_PROJECT_DIR)/include
include $(THEOS_MAKE_PATH)/tool.mk

include $(THEOS_MAKE_PATH)/aggregate.mk

after-install::
	install.exec "chmod 4755 /usr/bin/jmctl || true"