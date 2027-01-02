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
#include <notify.h>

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
    CFPreferencesAppSynchronize(CFSTR("com.mui.muiclean"));
    id paste = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("hidePasteAlert"), CFSTR("com.mui.muiclean")));
    id crumb = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("hideBreadcrumb"), CFSTR("com.mui.muiclean")));
    if (!paste || !crumb) {
        NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.mui.muiclean.plist"];
        if (!paste) paste = prefs[@"hidePasteAlert"];
        if (!crumb) crumb = prefs[@"hideBreadcrumb"];
    }
    mc_hidePaste = paste ? [paste boolValue] : YES;
    mc_hideCrumb = crumb ? [crumb boolValue] : YES;
    if (![[[NSProcessInfo processInfo] processName] isEqualToString:@"druid"]) {
        int token = 0;
        if (notify_register_check("com.mui.muiclean.hidePaste", &token) == NOTIFY_STATUS_OK) {
            notify_set_state(token, mc_hidePaste ? 1 : 2);
            notify_cancel(token);
        }
    }
}

static void mc_prefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)name; (void)object; (void)userInfo;
    mc_loadPrefs();
    mc_log(@"prefs reload hidePaste=%d hideCrumb=%d", mc_hidePaste, mc_hideCrumb);
}

static void mc_hideChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)observer; (void)object; (void)userInfo;
    mc_hidePaste = CFEqual(name, CFSTR("com.mui.muiclean/hide"));
    mc_log(@"hide notification hidePaste=%d", mc_hidePaste);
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
static void mc_collectLabels(UIView *v, int depth, NSMutableArray *out) {
    if (depth > 10) return;
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *s = [(UILabel *)v text];
        if (!s) s = [[(UILabel *)v attributedText] string];
        if (s.length) [out addObject:s];
    }
    for (UIView *sub in [v subviews]) mc_collectLabels(sub, depth + 1, out);
}
static char mc_loggedKey;
static void mc_checkBannerView(UIView *v) {
    @try {
        if (![v window]) return;
        NSString *cls = NSStringFromClass([v class]);
        BOOL interesting = [cls rangeOfString:@"Banner" options:NSCaseInsensitiveSearch].location != NSNotFound
            || [cls rangeOfString:@"Platter" options:NSCaseInsensitiveSearch].location != NSNotFound
            || [cls rangeOfString:@"ShortLook" options:NSCaseInsensitiveSearch].location != NSNotFound
            || [cls rangeOfString:@"HUD" options:NSCaseInsensitiveSearch].location != NSNotFound
            || [cls rangeOfString:@"Toast" options:NSCaseInsensitiveSearch].location != NSNotFound;
        if (!interesting) return;
        if ([cls hasPrefix:@"BNBanner"] && mc_hidePaste) {
            [v setHidden:YES];
            [v setAlpha:0];
            mc_log(@"BNBanner hidden class=%@", cls);
            return;
        }
        NSMutableArray *labels = [NSMutableArray array];
        mc_collectLabels(v, 0, labels);
        NSString *joined = [labels componentsJoinedByString:@" | "];
        if (joined.length && !objc_getAssociatedObject(v, &mc_loggedKey)) {
            objc_setAssociatedObject(v, &mc_loggedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            mc_log(@"banner labels class=%@ text=%@", cls, joined);
        }
        if (mc_hidePaste && ([joined rangeOfString:@"được dán"].location != NSNotFound
            || [joined rangeOfString:@"pasted from" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            [v setHidden:YES];
            [v setAlpha:0];
            mc_log(@"paste banner view hidden class=%@", cls);
        }
    } @catch (__unused NSException *e) {}
}
static IMP orig_didMoveToWindow = NULL;
static void mc_didMoveToWindow(id self, SEL _cmd) {
    if (orig_didMoveToWindow) ((void (*)(id, SEL))orig_didMoveToWindow)(self, _cmd);
    mc_checkBannerView(self);
}
static IMP orig_layoutSubviews = NULL;
static void mc_layoutSubviews(id self, SEL _cmd) {
    if (orig_layoutSubviews) ((void (*)(id, SEL))orig_layoutSubviews)(self, _cmd);
    mc_checkBannerView(self);
}

static IMP orig_labelSetText = NULL;
static void mc_labelSetText(id self, SEL _cmd, id text) {
    if (orig_labelSetText) ((void (*)(id, SEL, id))orig_labelSetText)(self, _cmd, text);
    @try {
        if (![text isKindOfClass:[NSString class]]) return;
        if ([text rangeOfString:@"được dán"].location == NSNotFound
            && [text rangeOfString:@"pasted from" options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        mc_log(@"paste label text=%@ hidePaste=%d", text, mc_hidePaste);
        if (!mc_hidePaste) return;
        UIView *v = self;
        for (int i = 0; i < 8 && [v superview]; i++) {
            v = [v superview];
            NSString *cls = NSStringFromClass([v class]);
            if ([cls rangeOfString:@"Platter" options:NSCaseInsensitiveSearch].location != NSNotFound
                || [cls rangeOfString:@"Banner" options:NSCaseInsensitiveSearch].location != NSNotFound
                || [cls rangeOfString:@"ShortLook" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [v setHidden:YES]; [v setAlpha:0];
                mc_log(@"paste banner hidden ancestor=%@", cls);
                break;
            }
        }
        [(UIView *)self setHidden:YES];
    } @catch (__unused NSException *e) {}
}

static IMP orig_labelSetAttr = NULL;
static void mc_labelSetAttr(id self, SEL _cmd, id attr) {
    if (orig_labelSetAttr) ((void (*)(id, SEL, id))orig_labelSetAttr)(self, _cmd, attr);
    @try {
        NSString *text = [attr respondsToSelector:@selector(string)] ? [attr string] : nil;
        if (!text) return;
        if ([text rangeOfString:@"được dán"].location == NSNotFound
            && [text rangeOfString:@"pasted from" options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        mc_log(@"paste attr label text=%@ hidePaste=%d", text, mc_hidePaste);
        if (!mc_hidePaste) return;
        UIView *v = self;
        for (int i = 0; i < 8 && [v superview]; i++) {
            v = [v superview];
            NSString *cls = NSStringFromClass([v class]);
            if ([cls rangeOfString:@"Platter" options:NSCaseInsensitiveSearch].location != NSNotFound
                || [cls rangeOfString:@"Banner" options:NSCaseInsensitiveSearch].location != NSNotFound
                || [cls rangeOfString:@"ShortLook" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [v setHidden:YES]; [v setAlpha:0];
                mc_log(@"paste banner hidden ancestor=%@", cls);
                break;
            }
        }
        [(UIView *)self setHidden:YES];
    } @catch (__unused NSException *e) {}
}

static IMP orig_announcePaste = NULL;
static void mc_announcePaste(id self, SEL _cmd, id arg) {
    uint64_t state = 0;
    int token = 0;
    if (notify_register_check("com.mui.muiclean.hidePaste", &token) == NOTIFY_STATUS_OK) {
        notify_get_state(token, &state);
        notify_cancel(token);
    }
    mc_log(@"announcePaste class=%@ state=%llu (SB hides view)", NSStringFromClass([self class]), state);
    if (orig_announcePaste) ((void (*)(id, SEL, id))orig_announcePaste)(self, _cmd, arg);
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
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            mc_hideChanged, CFSTR("com.mui.muiclean/hide"), NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            mc_hideChanged, CFSTR("com.mui.muiclean/show"), NULL,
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
        BOOL layoutHook = mc_hookInstanceMethod(objc_getClass("UIView"),
            sel_registerName("layoutSubviews"),
            (IMP)mc_layoutSubviews, &orig_layoutSubviews);
        BOOL labelHook = mc_hookInstanceMethod(objc_getClass("UILabel"),
            sel_registerName("setText:"),
            (IMP)mc_labelSetText, &orig_labelSetText);
        BOOL attrHook = mc_hookInstanceMethod(objc_getClass("UILabel"),
            sel_registerName("setAttributedText:"),
            (IMP)mc_labelSetAttr, &orig_labelSetAttr);
        BOOL druidHook = mc_hookInstanceMethod(objc_getClass("DRPasteAnnouncer"),
            sel_registerName("announcePaste:"),
            (IMP)mc_announcePaste, &orig_announcePaste);
        BOOL druidRemoteHook = mc_hookInstanceMethod(objc_getClass("DRRemotePasteAnnouncer"),
            sel_registerName("announcePaste:"),
            (IMP)mc_announcePaste, &orig_announcePaste);
        mc_log(@"view hook=%d layoutHook=%d labelHook=%d attrHook=%d druidHook=%d druidRemoteHook=%d", viewHook, layoutHook, labelHook, attrHook, druidHook, druidRemoteHook);
        mc_log(@"init 0.1.19-log process=%@ SBAlertItem=%@ pasteHook=%d crumbClass=%@ crumbHook=%d",
               [[NSProcessInfo processInfo] processName],
               alertItemCls ? NSStringFromClass(alertItemCls) : @"nil", pasteHook,
               crumbCls ? NSStringFromClass(crumbCls) : @"nil", crumbHook);
        mc_log(@"prefs hidePaste=%d hideCrumb=%d", mc_hidePaste, mc_hideCrumb);
    }
}
