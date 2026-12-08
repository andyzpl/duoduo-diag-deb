#import <UIKit/UIKit.h>
#import "DDPreferences.h"
#import "DDMenu.h"
#include "DDSortCore.h"

static id DDValue(id object, NSString *key) {
    @try { return [object valueForKey:key]; } @catch(NSException *exception) { return nil; }
}
static NSString *DDString(id value) { return [value isKindOfClass:[NSString class]]?value:@""; }
static NSArray *DDSorted(NSArray *items) {
    if(!DDEnabled(@"sortSearch") || ![items isKindOfClass:[NSArray class]] || items.count<2) return items;
    std::vector<dd::SortRow> rows;
    for(id item in items) {
        id flag=DDValue(item,@"canOut");
        NSString *desc=DDString(DDValue(item,@"waybillStatusDesc"));
        BOOL pending=([flag respondsToSelector:@selector(boolValue)] && [flag boolValue]) || [desc containsString:@"待自提"] || [desc containsString:@"待出库"];
        NSString *code=DDString(DDValue(item,@"pickupCode"));
        rows.push_back({(bool)pending,std::string(code.UTF8String?:"")});
    }
    auto indices=dd::sortedIndices(rows,DDEnabled(@"sortByCode"));
    NSMutableArray *result=[NSMutableArray arrayWithCapacity:items.count];
    for(size_t index:indices) [result addObject:items[index]];
    return result;
}
%hook AMYZPackageSearchResponseModel
- (NSArray *)items { return DDSorted(%orig); }
%end

// Only prefer complete fields already present in the current response.
// No extra lookup, inferred digits, or fabricated customer data.
%hook AMXNSearchPhoneItem
- (NSString *)desensitizeMobile {
    NSString *plain=DDString(DDValue(self,@"receiverMobile"));
    if(DDEnabled(@"plainSearch") && plain.length && ![plain containsString:@"*"]) return plain;
    return %orig;
}
- (NSString *)desensitizeName {
    NSString *plain=DDString(DDValue(self,@"receiverName"));
    if(DDEnabled(@"plainSearch") && plain.length && ![plain containsString:@"*"]) return plain;
    return %orig;
}
%end

%hook AMYZPackageSearchViewController
- (BOOL)topBannerEnable {
    if(DDEnabled(@"hideAds")) return NO;
    return %orig;
}
%end

%hook AMYZHomeResponseModel
- (NSArray *)menuList { return DDFilterMenus(%orig,@"home"); }
- (NSArray *)bannerList { if(DDEnabled(@"hideAds")) return @[]; return %orig; }
%end

%hook AMYZPersonalViewModel
- (void)updateContentWithResponseModel:(id)model {
    %orig;
    NSArray *sections=DDValue(self,@"sections");
    for(id section in sections) {
        NSArray *items=DDValue(section,@"itemModels");
        NSArray *filtered=DDFilterMenus(items,@"mine");
        if([filtered isKindOfClass:[NSArray class]]) {
            @try { [section setValue:[filtered mutableCopy] forKey:@"itemModels"]; } @catch(NSException *e) {}
        }
    }
}
%end

// Keep the app's section-based candidate binding and search-type-specific layout.
%hook AMYZPackageSearchUserChooseView
- (NSAttributedString *)getMobileCellTitleAttributedText:(id)model isMasked:(BOOL)masked {
    if(DDEnabled(@"plainSearch")) {
        NSString *mobile=DDString(DDValue(model,@"mobile"));
        BOOL complete=mobile.length>=7 && ![mobile containsString:@"*"];
        NSString *key=complete?@"nativeSearchCompleteCalls":@"nativeSearchMissingCalls";
        [DDPreferences() setInteger:[DDPreferences() integerForKey:key]+1 forKey:key];
        if(complete) return %orig(model,NO);
    }
    return %orig;
}
%end
