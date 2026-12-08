#import <UIKit/UIKit.h>
#import "DDPreferences.h"

static inline NSArray *DDFilterMenus(NSArray *items, NSString *scope) {
    if (![items isKindOfClass:[NSArray class]]) return items;
    NSString *catalogKey=[scope stringByAppendingString:@"Catalog"];
    NSString *hiddenKey=[scope stringByAppendingString:@"Hidden"];
    NSMutableArray *catalog=[[DDPreferences() stringArrayForKey:catalogKey] mutableCopy]?:[NSMutableArray array];
    NSArray *hidden=[DDPreferences() stringArrayForKey:hiddenKey]?:@[];
    NSMutableArray *result=[NSMutableArray array];
    BOOL changed=NO;
    for(id item in items) {
        NSString *title=nil;
        @try { title=[item valueForKey:@"title"]; } @catch(NSException *e) {}
        if(![title isKindOfClass:[NSString class]] || !title.length) {
            @try { title=[item valueForKey:@"name"]; } @catch(NSException *e) {}
        }
        if(![title isKindOfClass:[NSString class]] || !title.length) { [result addObject:item]; continue; }
        if(![catalog containsObject:title]) { [catalog addObject:title]; changed=YES; }
        if(![hidden containsObject:title] || [title containsString:@"设置"]) [result addObject:item];
    }
    if(changed) [DDPreferences() setObject:catalog forKey:catalogKey];
    NSArray *order=[DDPreferences() stringArrayForKey:[scope stringByAppendingString:@"Order"]];
    if(!order.count) return hidden.count?result:items;
    NSMutableArray *pool=[result mutableCopy], *arranged=[NSMutableArray array];
    for(NSString *name in order) {
        NSUInteger index=[pool indexOfObjectPassingTest:^BOOL(id item, NSUInteger idx, BOOL *stop) {
            NSString *title=nil;
            @try { title=[item valueForKey:@"title"]; } @catch(NSException *e) {}
            if(![title isKindOfClass:[NSString class]] || !title.length) { @try { title=[item valueForKey:@"name"]; } @catch(NSException *e) {} }
            return [title isKindOfClass:[NSString class]] && [title isEqualToString:name];
        }];
        if(index!=NSNotFound) { [arranged addObject:pool[index]]; [pool removeObjectAtIndex:index]; }
    }
    [arranged addObjectsFromArray:pool];
    return arranged;
}

@interface DDMenuController : UITableViewController
@property(nonatomic,copy) NSString *scope;
@property(nonatomic,copy) NSArray *names;
@end
