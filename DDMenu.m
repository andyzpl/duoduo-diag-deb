#import "DDMenu.h"
@implementation DDMenuController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=[self.scope isEqualToString:@"home"]?@"首页菜单":@"我的页面菜单";
    self.names=[DDPreferences() stringArrayForKey:[self.scope stringByAppendingString:@"Catalog"]]?:@[];
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=56;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.names.count; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.names.count?@"勾选表示显示，保持原生顺序。返回对应页面并刷新后应用。设置入口始终保留。":@"请先打开对应页面，再返回这里选择菜单。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"menu"];
    if(!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"menu"];
    NSString *name=self.names[path.row]; cell.textLabel.text=name;
    cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory=YES; cell.textLabel.numberOfLines=0;
    NSArray *hidden=[DDPreferences() stringArrayForKey:[self.scope stringByAppendingString:@"Hidden"]];
    BOOL visible=![hidden containsObject:name] || [name containsString:@"设置"];
    cell.accessoryType=visible?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
    cell.accessibilityValue=visible?@"显示":@"隐藏";
    cell.accessibilityTraits=UIAccessibilityTraitButton | (visible?UIAccessibilityTraitSelected:0);
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    NSString *name=self.names[path.row];
    if([name containsString:@"设置"]) return;
    NSString *key=[self.scope stringByAppendingString:@"Hidden"];
    NSMutableArray *hidden=[[DDPreferences() stringArrayForKey:key] mutableCopy]?:[NSMutableArray array];
    if([hidden containsObject:name]) [hidden removeObject:name]; else [hidden addObject:name];
    [DDPreferences() setObject:hidden forKey:key];
    [tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
}
@end
