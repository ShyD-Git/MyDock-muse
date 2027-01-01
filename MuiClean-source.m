// MuiClean 0.1.0-log - RootHide, chi nap vao SpringBoard.
// 1) An thong bao xac nhan dan iOS 16 (co che NoPasteAlerts16 cua 0xkuj, MIT):
//    SBAlertItem +activateAlertItem:, alert SBUserNotificationAlert co
//    _alertSource == "pasted" thi khong kich hoat, gui response + don dep.
// 2) An nut quay lai app truoc (breadcrumb tren status bar):
//    SBDeviceApplicationSceneStatusBarBreadcrumbProvider
//    +_shouldAddBreadcrumbToActivatingSceneEntity:sceneHandle:withTransitionContext:
//    tra NO (co che HideBreadcrumbs cua burc334, MIT; ban goc test iOS 18,
//    may Anh iOS 16.3.1 nen ban log nay kiem tra class/method co ton tai khong).
// Khong phu thuoc CydiaSubstrate: hook bang ObjC runtime.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdio.h>
#include <time.h>

static void mc_log(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[MuiClean] %@", msg);
    FILE *f = fopen("/var/mobile/Documents/MuiClean.log", "a");
    if (f) {
        time_t now = time(NULL);
        struct tm tmv;
        localtime_r(&now, &tmv);
        char buf[32];
        strftime(buf, sizeof(buf), "%Y-%m-%d %H:%M:%S", &tmv);
        fprintf(f, "%s %s\n", buf, [msg UTF8String]);
        fclose(f);
    }
}

static BOOL mc_hidePaste = YES;
static BOOL mc_hideCrumb = YES;

static void mc_loadPrefs(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.mui.muiclean.plist"];
    NSNumber *paste = prefs[@"hidePasteAlert"];
    NSNumber *crumb = prefs[@"hideBreadcrumb"];
    mc_hidePaste = paste ? [paste boolValue] : YES;
    mc_hideCrumb = crumb ? [crumb boolValue] : YES;
}

static void mc_prefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    mc_loadPrefs();
    mc_log(@"prefs reload hidePaste=%d hideCrumb=%d", mc_hidePaste, mc_hideCrumb);
}

static BOOL mc_hookClassMethod(Class cls, SEL sel, IMP imp, IMP *orig) {
    if (!cls) return NO;
    Method method = class_getClassMethod(cls, sel);
    if (!method) return NO;
    IMP old = method_getImplementation(method);
    Class meta = object_getClass((id)cls);
    if (class_addMethod(meta, sel, imp, method_getTypeEncoding(method))) {
        if (orig) *orig = old;
        return YES;
    }
    IMP prev = method_setImplementation(method, imp);
    if (orig) *orig = prev;
    return YES;
}

static id mc_getIvar(id obj, const char *name) {
    Class cls = object_getClass(obj);
    while (cls) {
        Ivar ivar = class_getInstanceVariable(cls, name);
        if (ivar) return object_getIvar(obj, ivar);
        cls = class_getSuperclass(cls);
    }
    return nil;
}

static BOOL mc_hookInstanceMethod(Class cls, SEL sel, IMP imp, IMP *orig) {
    if (!cls) return NO;
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NO;
    IMP old = method_getImplementation(method);
    if (class_addMethod(cls, sel, imp, method_getTypeEncoding(method))) {
        if (orig) *orig = old;
        return YES;
    }
    IMP prev = method_setImplementation(method, imp);
    if (orig) *orig = prev;
    return YES;
}

static id mc_safeValue(id obj, const char *selName) {
    SEL sel = sel_registerName(selName);
    if (obj && [obj respondsToSelector:sel]) return ((id (*)(id, SEL))objc_msgSend)(obj, sel);
    return nil;
}

// --- 1b) An banner dan trong BSBanner view ---
static BOOL mc_viewHasPasteText(UIView *v, int depth) {
    if (depth > 8) return NO;
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *s = [(UILabel *)v text];
        if (s && ([s rangeOfString:@"được dán"].location != NSNotFound
            || [s rangeOfString:@"pasted from" options:NSCaseInsensitiveSearch].location != NSNotFound)) return YES;
    }
    for (UIView *sub in [v subviews]) if (mc_viewHasPasteText(sub, depth + 1)) return YES;
    return NO;
}
static IMP orig_didMoveToWindow = NULL;
static void mc_didMoveToWindow(id self, SEL _cmd) {
    if (orig_didMoveToWindow) ((void (*)(id, SEL))orig_didMoveToWindow)(self, _cmd);
    @try {
        if (![self window] || !mc_hidePaste) return;
        NSString *cls = NSStringFromClass([self class]);
        if ([cls hasPrefix:@"BNBanner"] && mc_viewHasPasteText(self, 0)) {
            [(UIView *)self setHidden:YES];
            [(UIView *)self setAlpha:0];
            mc_log(@"paste banner view hidden class=%@", cls);
        }
    } @catch (__unused NSException *e) {}
}

// --- 1) An thong bao dan ---
static IMP orig_activateAlertItem = NULL;
static int mc_pasteCount = 0;

static int mc_alertLogCount = 0;
static void mc_activateAlertItem(id self, SEL _cmd, id alertItem) {
    if (mc_alertLogCount < 30) {
        mc_alertLogCount++;
        id src = mc_getIvar(alertItem, "_alertSource");
        id header = nil;
        SEL headerSel = sel_registerName("alertHeader");
        if ([alertItem respondsToSelector:headerSel]) header = ((id (*)(id, SEL))objc_msgSend)(alertItem, headerSel);
        mc_log(@"alert #%d class=%@ source=%@ header=%@", mc_alertLogCount,
               NSStringFromClass(object_getClass(alertItem)), src, header);
    }
    if (!mc_hidePaste) {
        if (orig_activateAlertItem) ((void (*)(id, SEL, id))orig_activateAlertItem)(self, _cmd, alertItem);
        return;
    }
    Class alertCls = objc_getClass("SBUserNotificationAlert");
    if (alertCls && [alertItem isKindOfClass:alertCls]) {
        id source = mc_getIvar(alertItem, "_alertSource");
        if ([source isKindOfClass:[NSString class]] && [source isEqualToString:@"pasted"]) {
            mc_pasteCount++;
            if (mc_pasteCount <= 5) mc_log(@"paste alert blocked #%d", mc_pasteCount);
            SEL setActivated = sel_registerName("_setActivated:");
            if ([alertItem respondsToSelector:setActivated]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(alertItem, setActivated, NO);
            }
            SEL sendResponse = sel_registerName("_sendResponseAndCleanUp:");
            if ([alertItem respondsToSelector:sendResponse]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(alertItem, sendResponse, YES);
            }
            return;
        }
    }
    if (orig_activateAlertItem) {
        ((void (*)(id, SEL, id))orig_activateAlertItem)(self, _cmd, alertItem);
    }
}

// --- 2) An breadcrumb quay lai app ---
static IMP orig_shouldAddBreadcrumb = NULL;
static int mc_crumbCount = 0;

static BOOL mc_shouldAddBreadcrumb(id self, SEL _cmd, id entity, id handle, id context) {
    if (!mc_hideCrumb) {
        if (orig_shouldAddBreadcrumb) return ((BOOL (*)(id, SEL, id, id, id))orig_shouldAddBreadcrumb)(self, _cmd, entity, handle, context);
        return YES;
    }
    (void)self; (void)_cmd; (void)entity; (void)handle; (void)context;
    mc_crumbCount++;
    if (mc_crumbCount <= 5) mc_log(@"breadcrumb blocked #%d", mc_crumbCount);
    return NO;
}

__attribute__((constructor))
static void MuiCleanInit(void) {
    @autoreleasepool {
        mc_loadPrefs();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            mc_prefsChanged, CFSTR("com.mui.muiclean/reload"), NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        Class alertItemCls = objc_getClass("SBAlertItem");
        BOOL pasteHook = mc_hookClassMethod(alertItemCls,
            sel_registerName("activateAlertItem:"),
            (IMP)mc_activateAlertItem, &orig_activateAlertItem);

        Class crumbCls = objc_getClass("SBDeviceApplicationSceneStatusBarBreadcrumbProvider");
        BOOL crumbHook = mc_hookClassMethod(crumbCls,
            sel_registerName("_shouldAddBreadcrumbToActivatingSceneEntity:sceneHandle:withTransitionContext:"),
            (IMP)mc_shouldAddBreadcrumb, &orig_shouldAddBreadcrumb);

        BOOL viewHook = mc_hookInstanceMethod(objc_getClass("UIView"),
            sel_registerName("didMoveToWindow"),
            (IMP)mc_didMoveToWindow, &orig_didMoveToWindow);
        mc_log(@"view hook=%d", viewHook);
        mc_log(@"init 0.1.9-log process=%@ SBAlertItem=%@ pasteHook=%d crumbClass=%@ crumbHook=%d",
               [[NSProcessInfo processInfo] processName],
               alertItemCls ? NSStringFromClass(alertItemCls) : @"nil", pasteHook,
               crumbCls ? NSStringFromClass(crumbCls) : @"nil", crumbHook);
        mc_log(@"prefs hidePaste=%d hideCrumb=%d", mc_hidePaste, mc_hideCrumb);
    }
}
