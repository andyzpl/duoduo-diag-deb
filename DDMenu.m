#import "DDMenu.h"
@implementation DDMenuController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=[self.scope isEqualToString:@"home"]?@"首页菜单":@"我的页面菜单";
    self.names=[DDPreferences() stringArrayForKey:[self.scope stringByAppendingString:@"Catalog"]]?:@[];
    NSMutableArray *ordered=[NSMutableArray array];
    for(NSString *name in [DDPreferences() stringArrayForKey:[self.scope stringByAppendingString:@"Order"]]) if([self.names containsObject:name] && ![ordered containsObject:name]) [ordered addObject:name];
    for(NSString *name in self.names) if(![ordered containsObject:name]) [ordered addObject:name];
    self.names=ordered;
    self.navigationItem.rightBarButtonItem=self.editButtonItem;
    self.navigationItem.leftItemsSupplementBackButton=YES;
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"恢复顺序" style:UIBarButtonItemStylePlain target:self action:@selector(resetOrder)];
    self.tableView.allowsSelectionDuringEditing=YES;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=56;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.names.count; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.names.count?@"勾选表示显示；点编辑后拖动右侧手柄调整顺序。返回对应页面并刷新后应用。恢复顺序保留显隐选择。设置入口始终保留。":@"请先打开对应页面，再返回这里选择菜单。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"menu"];
    if(!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"menu"];
    NSString *name=self.names[path.row]; cell.textLabel.text=name;
    cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory=YES; cell.textLabel.numberOfLines=0;
    NSArray *hidden=[DDPreferences() stringArrayForKey:[self.scope stringByAppendingString:@"Hidden"]];
    BOOL visible=![hidden containsObject:name] || [name containsString:@"设置"];
    cell.accessoryType=visible?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
    cell.detailTextLabel.text=visible?@"显示":@"已隐藏";
    cell.detailTextLabel.textColor=[UIColor secondaryLabelColor];
    cell.detailTextLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.accessibilityValue=visible?@"显示":@"已隐藏";
    cell.accessibilityTraits=UIAccessibilityTraitButton | (visible?UIAccessibilityTraitSelected:0);
    __weak DDMenuController *weakSelf=self;
    UIAccessibilityCustomAction *up=[[UIAccessibilityCustomAction alloc] initWithName:@"上移" actionHandler:^BOOL(UIAccessibilityCustomAction *action) { return [weakSelf moveName:name direction:-1]; }];
    UIAccessibilityCustomAction *down=[[UIAccessibilityCustomAction alloc] initWithName:@"下移" actionHandler:^BOOL(UIAccessibilityCustomAction *action) { return [weakSelf moveName:name direction:1]; }];
    cell.accessibilityCustomActions=@[up,down];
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
- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)path { return YES; }
- (UITableViewCellEditingStyle)tableView:(UITableView *)table editingStyleForRowAtIndexPath:(NSIndexPath *)path { return UITableViewCellEditingStyleNone; }
- (BOOL)tableView:(UITableView *)table shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)path { return NO; }
- (void)tableView:(UITableView *)table moveRowAtIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    NSMutableArray *names=[self.names mutableCopy];
    NSString *name=names[source.row]; [names removeObjectAtIndex:source.row]; [names insertObject:name atIndex:destination.row];
    self.names=names;
    [DDPreferences() setObject:names forKey:[self.scope stringByAppendingString:@"Order"]];
}
- (BOOL)moveName:(NSString *)name direction:(NSInteger)direction {
    NSUInteger index=[self.names indexOfObject:name];
    NSInteger destination=(NSInteger)index+direction;
    if(index==NSNotFound || destination<0 || destination>=(NSInteger)self.names.count) return NO;
    [self tableView:self.tableView moveRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0] toIndexPath:[NSIndexPath indexPathForRow:destination inSection:0]];
    [self.tableView reloadData];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"顺序已保存");
    return YES;
}
- (void)resetOrder {
    [DDPreferences() removeObjectForKey:[self.scope stringByAppendingString:@"Order"]];
    self.names=[DDPreferences() stringArrayForKey:[self.scope stringByAppendingString:@"Catalog"]]?:@[];
    [self.tableView reloadData];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"已恢复默认顺序，显隐选择保留");
}
@end
