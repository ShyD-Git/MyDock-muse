// MuiClean preference pane: hai cong tac bat/tat trong Cai dat.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

@interface PSSpecifier : NSObject
@end

@interface PSListController : NSObject
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
@end

@interface MuiCleanPrefsController : PSListController
@end

@implementation MuiCleanPrefsController
- (NSArray *)specifiers {
    return [self loadSpecifiersFromPlistName:@"MuiCleanPrefs" target:self];
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mui.muiclean/reload"), NULL, NULL, YES);
}
@end
