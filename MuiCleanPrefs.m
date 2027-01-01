// MuiClean preference pane: hai cong tac bat/tat trong Cai dat.
// Specifier dung bang code, khong doc plist (ban 0.1.0 menu trong vi
// loadSpecifiersFromPlistName khong nap duoc plist trong bundle).
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>

typedef NSInteger PSCellType;
enum { PSGroupCell = 0, PSSwitchCell = 6 };

@interface PSSpecifier : NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(PSCellType)cell edit:(Class)edit;
+ (instancetype)emptyGroupSpecifier;
- (void)setProperty:(id)property forKey:(NSString *)key;
@end

@interface PSListController : NSObject
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
- (id)readPreferenceValue:(PSSpecifier *)specifier;
@end

@interface MuiCleanPrefsController : PSListController
@end

static void mc_prefsLog(const char *msg) {
    FILE *f = fopen("/var/mobile/Documents/MuiCleanPrefs.log", "a");
    if (f) { fprintf(f, "%s\n", msg); fclose(f); }
}

__attribute__((constructor))
static void MuiCleanPrefsInit(void) { mc_prefsLog("prefs bundle loaded 0.1.2"); }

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
    mc_prefsLog("specifiers called");
    PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
    [group setProperty:@"MuiClean" forKey:@"label"];
    return @[group,
        [self switchSpecifierNamed:@"Ẩn thông báo dán" key:@"hidePasteAlert"],
        [self switchSpecifierNamed:@"Ẩn nút quay lại app trước" key:@"hideBreadcrumb"]];
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mui.muiclean/reload"), NULL, NULL, YES);
}
@end
