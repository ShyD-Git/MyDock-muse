// MyDock preference pane 2.9.18: slider + thu tu/bat tat tung nut + dat lai.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <math.h>

typedef NSInteger PSCellType;
enum { PSGroupCell = 0, PSSliderCell = 5, PSSwitchCell = 6, PSButtonCell = 13 };

@interface PSSpecifier : NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(PSCellType)cell edit:(Class)edit;
+ (instancetype)emptyGroupSpecifier;
- (void)setProperty:(id)property forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
@property (nonatomic) SEL buttonAction;
@end

@interface PSListController : NSObject
- (void)reloadSpecifiers;
@end

@interface MyDockPrefsController : PSListController
@end

static NSString *md_prefsPath = @"/var/mobile/Library/Preferences/com.mui.mydock.plist";

@implementation MyDockPrefsController
- (PSSpecifier *)baseSpecifierNamed:(NSString *)name key:(NSString *)key cell:(PSCellType)cell def:(id)def {
    PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:name target:self
        set:@selector(setPreferenceValue:specifier:) get:@selector(readPreferenceValue:)
        detail:nil cell:cell edit:nil];
    [s setProperty:@"com.mui.mydock" forKey:@"defaults"];
    [s setProperty:key forKey:@"key"];
    [s setProperty:def forKey:@"default"];
    [s setProperty:@"com.mui.mydock/reload" forKey:@"PostNotification"];
    return s;
}
- (PSSpecifier *)sliderNamed:(NSString *)name key:(NSString *)key min:(double)min max:(double)max def:(double)def {
    PSSpecifier *s = [self baseSpecifierNamed:name key:key cell:PSSliderCell def:@(def)];
    [s setProperty:@(min) forKey:@"min"];
    [s setProperty:@(max) forKey:@"max"];
    [s setProperty:@YES forKey:@"showValue"];
    return s;
}
- (NSArray *)specifiers {
    NSMutableArray *specs = [NSMutableArray array];
    PSSpecifier *g1 = [PSSpecifier emptyGroupSpecifier];
    [g1 setProperty:@"MyDock" forKey:@"label"];
    [specs addObject:g1];
    [specs addObject:[self sliderNamed:@"Độ cao hàng nút" key:@"rowOffset" min:-60 max:-10 def:-35]];
    [specs addObject:[self sliderNamed:@"Giãn cách icon" key:@"spacerWidth" min:4 max:28 def:16]];
    [specs addObject:[self sliderNamed:@"Kích thước icon" key:@"iconScale" min:0.5 max:1.2 def:0.8]];

    NSArray *buttons = @[
        @[@"undo", @"Undo", @1], @[@"copy", @"Copy", @2],
        @[@"selectall", @"Select All", @3], @[@"paste", @"Dán", @4],
        @[@"translate", @"Dịch", @5], @[@"quote", @"Trích dẫn", @6],
        @[@"dismiss", @"Ẩn bàn phím", @7],
    ];
    PSSpecifier *g2 = [PSSpecifier emptyGroupSpecifier];
    [g2 setProperty:@"Vị trí nút (1-7)" forKey:@"label"];
    [specs addObject:g2];
    for (NSArray *b in buttons) {
        [specs addObject:[self sliderNamed:b[1]
            key:[@"order_" stringByAppendingString:b[0]]
            min:1 max:7 def:[b[2] doubleValue]]];
    }
    PSSpecifier *g3 = [PSSpecifier emptyGroupSpecifier];
    [g3 setProperty:@"Bật/tắt nút" forKey:@"label"];
    [specs addObject:g3];
    for (NSArray *b in buttons) {
        [specs addObject:[self baseSpecifierNamed:b[1]
            key:[@"enabled_" stringByAppendingString:b[0]] cell:PSSwitchCell def:@YES]];
    }
    PSSpecifier *g4 = [PSSpecifier emptyGroupSpecifier];
    [specs addObject:g4];
    PSSpecifier *reset = [PSSpecifier preferenceSpecifierNamed:@"Đặt lại mặc định" target:self
        set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
    reset.buttonAction = @selector(resetPrefs);
    [reset setProperty:@"resetPrefs" forKey:@"action"];
    [specs addObject:reset];

    @try { [self setValue:specs forKey:@"_specifiers"]; } @catch (NSException *e) {}
    return specs;
}
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:md_prefsPath];
    id value = prefs[key];
    return value ?: [specifier propertyForKey:@"default"];
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key hasPrefix:@"order_"]) {
        NSInteger v = (NSInteger)llround([value doubleValue]);
        if (v < 1) v = 1; if (v > 7) v = 7;
        value = @(v);
    }
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:md_prefsPath] ?: [NSMutableDictionary dictionary];
    prefs[key] = value;
    [prefs writeToFile:md_prefsPath atomically:YES];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mui.mydock/reload"), NULL, NULL, YES);
}
- (void)resetPrefs {
    [[NSFileManager defaultManager] removeItemAtPath:md_prefsPath error:nil];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mui.mydock/reload"), NULL, NULL, YES);
    @try { [self setValue:nil forKey:@"_specifiers"]; } @catch (NSException *e) {}
    if ([self respondsToSelector:@selector(reloadSpecifiers)]) [self reloadSpecifiers];
}
@end
