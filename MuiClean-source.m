
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static BOOL mc_hidePaste = YES;
static BOOL mc_hideCrumb = YES;
static NSString *mc_prefsPath = @"/var/mobile/Library/Preferences/com.mui.muiclean.plist";

static void mc_loadPrefs(void) {
    @try {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:mc_prefsPath];
        if (d) {
            id a = d[@"hidePasteAlert"]; if (a) mc_hidePaste = [a boolValue];
            id b = d[@"hideBreadcrumb"]; if (b) mc_hideCrumb = [b boolValue];
        }
    } @catch (NSException *e) {}
}
static void mc_reloadCb(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef u) { mc_loadPrefs(); }

// --- Paste banner: hide BNBanner views in SpringBoard ---
static IMP orig_didMoveToWindow = NULL;
static IMP orig_layoutSubviews = NULL;
static void mc_checkView(UIView *v) {
    @try {
        if (!mc_hidePaste || ![v window]) return;
        if ([NSStringFromClass([v class]) hasPrefix:@"BNBanner"]) {
            [v setHidden:YES]; [v setAlpha:0];
        }
    } @catch (NSException *e) {}
}
static void mc_didMoveToWindow(UIView *self, SEL _cmd) {
    if (orig_didMoveToWindow) ((void (*)(id, SEL))orig_didMoveToWindow)(self, _cmd);
    mc_checkView(self);
}
static void mc_layoutSubviews(UIView *self, SEL _cmd) {
    if (orig_layoutSubviews) ((void (*)(id, SEL))orig_layoutSubviews)(self, _cmd);
    mc_checkView(self);
}

// --- Allow Paste alert ---
static IMP orig_activateAlertItem = NULL;
static void mc_activateAlertItem(id self, SEL _cmd, id item) {
    @try {
        if (mc_hidePaste && item && [NSStringFromClass([item class]) isEqualToString:@"SBUserNotificationAlert"]) {
            id src = nil;
            @try { src = [item valueForKey:@"_alertSource"]; } @catch (NSException *e) {}
            if ([src isEqualToString:@"pasted"]) {
                @try { [item setValue:@NO forKey:@"_activated"]; } @catch (NSException *e) {}
                SEL cleanup = NSSelectorFromString(@"_sendResponseAndCleanUp:");
                if ([item respondsToSelector:cleanup]) {
                    ((void (*)(id, SEL, BOOL))[item methodForSelector:cleanup])(item, cleanup, YES);
                }
                return;
            }
        }
    } @catch (NSException *e) {}
    if (orig_activateAlertItem) ((void (*)(id, SEL, id))orig_activateAlertItem)(self, _cmd, item);
}

// --- Breadcrumb ---
static IMP orig_shouldAddBreadcrumb = NULL;
static BOOL mc_shouldAddBreadcrumb(id self, SEL _cmd, id a, id b, id c) {
    if (mc_hideCrumb) return NO;
    if (orig_shouldAddBreadcrumb) return ((BOOL (*)(id, SEL, id, id, id))orig_shouldAddBreadcrumb)(self, _cmd, a, b, c);
    return YES;
}

__attribute__((constructor))
static void mc_init(void) {
    @autoreleasepool {
        mc_loadPrefs();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, mc_reloadCb,
            CFSTR("com.mui.muiclean/reload"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        NSString *proc = [[NSProcessInfo processInfo] processName];
        if ([proc isEqualToString:@"SpringBoard"]) {
            Method m1 = class_getInstanceMethod([UIView class], @selector(didMoveToWindow));
            if (m1) { orig_didMoveToWindow = method_getImplementation(m1); method_setImplementation(m1, (IMP)mc_didMoveToWindow); }
            Method m2 = class_getInstanceMethod([UIView class], @selector(layoutSubviews));
            if (m2) { orig_layoutSubviews = method_getImplementation(m2); method_setImplementation(m2, (IMP)mc_layoutSubviews); }
            Class alertCls = NSClassFromString(@"SBAlertItem");
            if (alertCls) {
                Method m = class_getClassMethod(alertCls, NSSelectorFromString(@"activateAlertItem:"));
                if (m) { orig_activateAlertItem = method_getImplementation(m); method_setImplementation(m, (IMP)mc_activateAlertItem); }
            }
            Class crumbCls = NSClassFromString(@"SBDeviceApplicationSceneStatusBarBreadcrumbProvider");
            if (crumbCls) {
                Method m = class_getClassMethod(crumbCls, NSSelectorFromString(@"_shouldAddBreadcrumbToActivatingSceneEntity:sceneHandle:withTransitionContext:"));
                if (m) { orig_shouldAddBreadcrumb = method_getImplementation(m); method_setImplementation(m, (IMP)mc_shouldAddBreadcrumb); }
            }
        }
    }
}
