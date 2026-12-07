#import <Foundation/Foundation.h>
static NSString *const DDPreferencesChanged = @"com.yg.duoduolite.changed";
static inline NSUserDefaults *DDPreferences(void) {
    static inline NSUserDefaults *prefs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefs = [[NSUserDefaults alloc] initWithSuiteName:@"com.yg.duoduolite"];
        [prefs registerDefaults:@{@"hideAds":@NO, @"plainSearch":@NO, @"sortSearch":@NO,
            @"sortByCode":@YES}];
    });
    return prefs;
}
static inline BOOL DDEnabled(NSString *key) { return [DDPreferences() boolForKey:key]; }
static inline void DDSetEnabled(NSString *key, BOOL enabled) {
    [DDPreferences() setBool:enabled forKey:key];
    [[NSNotificationCenter defaultCenter] postNotificationName:DDPreferencesChanged object:nil];
}
