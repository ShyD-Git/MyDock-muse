// MuiClean preference pane: hai cong tac bat/tat trong Cai dat.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <notify.h>

typedef NSInteger PSCellType;
enum { PSGroupCell = 0, PSSwitchCell = 6 };

@interface PSSpecifier : NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(PSCellType)cell edit:(Class)edit;
+ (instancetype)emptyGroupSpecifier;
- (void)setProperty:(id)property forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
@end

@interface PSListController : NSObject
@end

@interface MuiCleanPrefsController : PSListController
@end

static void mc_prefsLog(const char *msg) {
    FILE *f = fopen("/var/mobile/Documents/MuiCleanPrefs.log", "a");
    if (f) { fprintf(f, "%s\n", msg); fclose(f); }
}

__attribute__((constructor))
static void MuiCleanPrefsInit(void) { mc_prefsLog("prefs bundle loaded 0.1.4"); }

@implementation MuiCleanPrefsController
- (PSSpecifier *)switchSpecifierNamed:(NSString *)name key:(NSString *)key {
    PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:name
        target:self
        set:@selector(setPreferenceValue:specifier:)
        get:@selector(readPreferenceValue:)
        detail:nil
        cell:PSSwitchCell
        edit:nil];
    [specifier setProperty:@"com.mui.muiclean" forKey:@"defaults"];
    [specifier setProperty:key forKey:@"key"];
    [specifier setProperty:@YES forKey:@"default"];
    [specifier setProperty:@"com.mui.muiclean/reload" forKey:@"PostNotification"];
    return specifier;
}
- (NSArray *)specifiers {
    PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
    [group setProperty:@"MuiClean" forKey:@"label"];
    NSArray *specs = @[group,
        [self switchSpecifierNamed:@"Ẩn thông báo dán" key:@"hidePasteAlert"],
        [self switchSpecifierNamed:@"Ẩn nút quay lại app trước" key:@"hideBreadcrumb"]];
    @try { [self setValue:specs forKey:@"_specifiers"]; } @catch (id e) { mc_prefsLog("set _specifiers failed"); }
    char buf[64];
    snprintf(buf, sizeof(buf), "specifiers called count=%lu", (unsigned long)specs.count);
    mc_prefsLog(buf);
    return specs;
}
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.mui.muiclean.plist"];
    id value = prefs[key];
    char buf[160];
    snprintf(buf, sizeof(buf), "get %s=%s", key.UTF8String, value ? ([value boolValue] ? "1" : "0") : "default1");
    mc_prefsLog(buf);
    return value ?: @YES;
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    NSString *path = @"/var/mobile/Library/Preferences/com.mui.muiclean.plist";
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:path] ?: [NSMutableDictionary dictionary];
    prefs[key] = value;
    BOOL ok = [prefs writeToFile:path atomically:YES];
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, CFSTR("com.mui.muiclean"));
    CFPreferencesAppSynchronize(CFSTR("com.mui.muiclean"));
    if ([key isEqualToString:@"hidePasteAlert"]) {
        int token = 0;
        if (notify_register_check("com.mui.muiclean.hidePaste", &token) == NOTIFY_STATUS_OK) {
            notify_set_state(token, [value boolValue] ? 1 : 2);
            notify_cancel(token);
        }
    }
    char buf[160];
    snprintf(buf, sizeof(buf), "set %s=%d write=%d", key.UTF8String, [value boolValue], ok);
    mc_prefsLog(buf);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mui.muiclean/reload"), NULL, NULL, YES);
    if ([key isEqualToString:@"hidePasteAlert"]) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            [value boolValue] ? CFSTR("com.mui.muiclean/hide") : CFSTR("com.mui.muiclean/show"), NULL, NULL, YES);
    }
}
@end
