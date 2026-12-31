#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <stdint.h>
#import <substrate.h>

typedef struct {
    uint64_t lo;
    uint64_t hi;
} FrameSwiftString;

typedef void *(*BridgeToObjCFn)(uint64_t lo, uint64_t hi);
typedef FrameSwiftString (*BridgeFromObjCFn)(void *ns);
typedef void (*SwiftReleaseFn)(uint64_t obj);

static const void *g_swift_string_metadata = NULL;
static BridgeToObjCFn g_bridge_to_objc = NULL;
static BridgeFromObjCFn g_bridge_from_objc = NULL;
static SwiftReleaseFn g_swift_bridge_release = NULL;

extern "C" {
void *g_orig_swiftui_text_init = NULL;
void *g_orig_swiftui_toggle_init = NULL;

void framezh_hook_text_init(void);
void framezh_hook_toggle_init(void);
void framezh_rewrite_swift_string_in_place(void *srcPtr, const void *typeMeta);
}

static NSDictionary<NSString *, NSString *> *framezh_exactMap(void) {
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            // 底部导航与主页面标题
            @"Catalogue": @"壁纸库",
            @"Settings": @"设置",
            @"Library": @"本地库",
            @"Saved": @"已保存",
            @"Downloads": @"下载管理",
            @"More": @"更多",

            // 屏幕选择器与主操作按钮
            @"Both": @"双屏共用",
            @"Home": @"主屏",
            @"Lock": @"锁屏",
            @"Homescreen": @"主屏",
            @"Lockscreen": @"锁屏",
            @"Both Screens": @"双屏共用",
            @"Use Local": @"本地视频",
            @"Use Saved": @"已存视频",
            @"Unset": @"移除壁纸",
            @"Set": @"设为壁纸",
            @"Preview": @"预览",
            @"Download": @"下载",
            @"Delete": @"删除",
            @"Choose": @"选择",
            @"Select": @"选择",
            @"Apply": @"应用",
            @"Cancel": @"取消",
            @"Done": @"完成",
            @"OK": @"确定",
            @"Confirm": @"确认",
            @"Close": @"关闭",
            @"Back": @"返回",
            @"Reset": @"重置",
            @"Share": @"分享",
            @"Search": @"搜索",
            @"Refresh": @"刷新",
            @"Retry": @"重试",
            @"Pause": @"暂停",
            @"Resume": @"继续",
            @"Play": @"播放",
            @"Stop": @"停止",
            @"Mute": @"静音",
            @"Unmute": @"取消静音",
            @"Volume": @"音量",
            @"Name": @"名称",

            // 空状态与下载状态
            @"~ Empty ~": @"~ 未设置壁纸 ~",
            @"Empty": @"空",
            @"No Videos": @"暂无视频",
            @"There is no download currently.": @"当前没有下载任务。",
            @"Preparing...": @"准备中...",
            @"Loading...": @"加载中...",
            @"Downloading": @"下载中",
            @"Downloading...": @"下载中...",
            @"Paused": @"已暂停",
            @"Cancelled": @"已取消",
            @"Completed": @"已完成",
            @"Failed": @"失败",
            @"Unknown": @"未知",

            // 设置页分组标题（全大写 / 首字母大写）
            @"MASTER": @"总控开关",
            @"Master": @"总控开关",
            @"FADE": @"图标淡出",
            @"Fade": @"图标淡出",
            @"MISC": @"其他选项",
            @"Misc": @"其他选项",
            @"GENERAL": @"通用",
            @"General": @"通用",
            @"AUDIO": @"音频",
            @"Audio": @"音频",
            @"ABOUT": @"关于",
            @"About": @"关于",

            // 设置页开关项
            @"Enabled": @"启用 Frame",
            @"Enable": @"启用",
            @"Enable Frame": @"启用 Frame",
            @"Disable On LPM": @"低电量模式自动禁用",
            @"Disable on LPM": @"低电量模式自动禁用",
            @"Pause in Apps": @"应用内自动暂停",
            @"Pause In Apps": @"应用内自动暂停",
            @"Fade Enabled": @"启用图标淡出",
            @"Sync Ringer Volume": @"同步铃声音量",
            @"Fix Blur": @"透明底栏（隐藏 Dock 背景）",

            // 设置页格式化键（SwiftUI LocalizedStringKey）
            @"Fade Alpha: %.2f": @"淡出透明度：%.2f",
            @"Inactivity Duration: %.1f": @"无操作等待：%.1f 秒",
            @"Error: %@": @"错误：%@",
            @"Migration Error: %@": @"数据迁移错误：%@",
            @"%lld videos": @"%lld 个视频",
            @"%@ videos": @"%@ 个视频",
            @"%d videos": @"%d 个视频",

            // 设置页底部详细说明文字
            @"Enable \"Disable on LPM\" to automatically disable Frame on Low Power Mode.":
                @"开启“低电量模式自动禁用”可在开启系统低电量模式时自动关闭动态壁纸并释放解码器。",
            @"Enable \"Pause in Apps\" to save battery.":
                @"开启“应用内自动暂停”可在打开任意应用时自动暂停播放以大幅省电。",
            @"Be fully absorbed in your video wallpaper as the home screen icons fade to a set transparency after a set period of inactivity.":
                @"主屏静置达到设定时间后，桌面图标将自动淡出至设定透明度，让你更沉浸地欣赏动态壁纸。",
            @"This option allows you to change the ringer volume with the volume buttons when Frame is enabled, by syncing the ringer volume to the media volume.":
                @"开启后可将铃声音量与媒体音量同步，便于在启用 Frame 时使用侧边音量键调节铃声。",
            @"Enable this option if the folders'/dock's backgrounds appear fixed despite the video playing below them. It's side-effect is mild to serious lagging when editing homescreen. Requires a respring to apply.":
                @"开启后自动隐藏底部 Dock 栏背景底板，让动态壁纸从屏幕顶部到底部完整透出（零额外耗电、零卡顿；切换后返回桌面即刻生效）。"
        };
    });
    return map;
}

static NSString *framezh_translate(NSString *str) {
    if (![str isKindOfClass:[NSString class]] || str.length == 0) {
        return str;
    }

    // 快速过滤：首字符非 ASCII（如已是中文、emoji 或数字开头且不含 " videos"）直接零开销跳过
    unichar first = [str characterAtIndex:0];
    if (first > 127) {
        return str;
    }

    NSString *mapped = framezh_exactMap()[str];
    if (mapped) {
        return mapped;
    }

    // 动态前缀匹配（处理已格式化后的字符串，例如 SwiftUI Text(String)）
    if ([str hasPrefix:@"Fade Alpha: "]) {
        return [@"淡出透明度：" stringByAppendingString:[str substringFromIndex:12]];
    }
    if ([str hasPrefix:@"Inactivity Duration: "]) {
        NSString *tail = [str substringFromIndex:21];
        if (![tail hasSuffix:@"秒"]) {
            return [NSString stringWithFormat:@"无操作等待：%@ 秒", tail];
        }
        return [@"无操作等待：" stringByAppendingString:tail];
    }
    if ([str hasPrefix:@"Error: "]) {
        return [@"错误：" stringByAppendingString:[str substringFromIndex:7]];
    }
    if ([str hasPrefix:@"Migration Error: "]) {
        return [@"数据迁移错误：" stringByAppendingString:[str substringFromIndex:17]];
    }

    // 动态后缀匹配（例如 "12 videos" -> "12 个视频"）
    if ([str hasSuffix:@" videos"] && str.length > 7) {
        NSString *prefix = [str substringToIndex:str.length - 7];
        NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
        if (prefix.length > 0 && [[prefix stringByTrimmingCharactersInSet:digits] length] == 0) {
            return [prefix stringByAppendingString:@" 个视频"];
        }
    }

    return str;
}

#pragma mark - 1. SwiftUI LocalizedStringKey 主拦截层

%hook NSBundle

- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)tableName {
    if (self == [NSBundle mainBundle] && (tableName == nil || tableName.length == 0 || [tableName isEqualToString:@"Localizable"])) {
        if (key.length > 0) {
            NSString *zh = framezh_translate(key);
            if (zh && ![zh isEqualToString:key]) {
                return zh;
            }
        }
        if (value.length > 0) {
            NSString *zhVal = framezh_translate(value);
            if (zhVal && ![zhVal isEqualToString:value]) {
                return zhVal;
            }
        }
    }
    return %orig;
}

%end

#pragma mark - 2. UIKit 原生控件安全兜底拦截层（严禁 Hook NSAttributedString 以免破坏 iOS 16 SwiftUI NSRLEArray 长度一致）

%hook UILabel

- (void)setText:(NSString *)text {
    %orig(framezh_translate(text));
}

%end

%hook UIButton

- (void)setTitle:(NSString *)title forState:(UIControlState)state {
    %orig(framezh_translate(title), state);
}

%end

%hook UINavigationItem

- (void)setTitle:(NSString *)title {
    %orig(framezh_translate(title));
}

%end

%hook UITabBarItem

- (void)setTitle:(NSString *)title {
    %orig(framezh_translate(title));
}

%end

%hook UISearchBar

- (void)setPlaceholder:(NSString *)placeholder {
    %orig(framezh_translate(placeholder));
}

%end

%hook UISegmentedControl

- (void)insertSegmentWithTitle:(NSString *)title atIndex:(NSUInteger)segment animated:(BOOL)animated {
    %orig(framezh_translate(title), segment, animated);
}

- (void)setTitle:(NSString *)title forSegmentAtIndex:(NSUInteger)segment {
    %orig(framezh_translate(title), segment);
}

%end

%hook UIAlertController

+ (instancetype)alertControllerWithTitle:(NSString *)title message:(NSString *)message preferredStyle:(UIAlertControllerStyle)preferredStyle {
    return %orig(framezh_translate(title), framezh_translate(message), preferredStyle);
}

- (void)setTitle:(NSString *)title {
    %orig(framezh_translate(title));
}

- (void)setMessage:(NSString *)message {
    %orig(framezh_translate(message));
}

%end

%hook UIAlertAction

+ (instancetype)actionWithTitle:(NSString *)title style:(UIAlertActionStyle)style handler:(void (^)(UIAlertAction *action))handler {
    return %orig(framezh_translate(title), style, handler);
}

%end

#pragma mark - 3. SwiftUI Text<StringProtocol> & Toggle<StringProtocol> 原生入口汉化

extern "C" void framezh_rewrite_swift_string_in_place(void *srcPtr, const void *typeMeta) {
    if (!srcPtr || !typeMeta || typeMeta != g_swift_string_metadata) {
        return;
    }
    if (!g_bridge_to_objc || !g_bridge_from_objc) {
        return;
    }
    @autoreleasepool {
        FrameSwiftString *slot = (FrameSwiftString *)srcPtr;
        FrameSwiftString cur = *slot;
        void *rawNS = g_bridge_to_objc(cur.lo, cur.hi);
        if (!rawNS) {
            return;
        }
        NSString *ns = (__bridge_transfer NSString *)rawNS;
        NSString *zh = framezh_translate(ns);
        if (!zh || zh == ns || [zh isEqualToString:ns]) {
            return;
        }
        FrameSwiftString newStr = g_bridge_from_objc((__bridge void *)zh);
        *slot = newStr;
        // 仅当旧串为堆分配的桥接对象（非 small string / immortal string）时释放旧所有权
        if (g_swift_bridge_release && cur.hi != 0 && (cur.hi & 0x6000000000000000ULL) == 0) {
            g_swift_bridge_release(cur.hi);
        }
    }
}

%ctor {
    %init;

    g_swift_string_metadata = dlsym(RTLD_DEFAULT, "$sSSN");
    g_bridge_to_objc = (BridgeToObjCFn)dlsym(RTLD_DEFAULT, "$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF");
    g_bridge_from_objc = (BridgeFromObjCFn)dlsym(RTLD_DEFAULT, "$sSS10FoundationE36_unconditionallyBridgeFromObjectiveCySSSo8NSStringCSgFZ");
    g_swift_bridge_release = (SwiftReleaseFn)dlsym(RTLD_DEFAULT, "swift_bridgeObjectRelease");

    if (g_swift_string_metadata && g_bridge_to_objc && g_bridge_from_objc) {
        void *textInitSym = dlsym(RTLD_DEFAULT, "$s7SwiftUI4TextVyACxcSyRzlufC");
        if (textInitSym) {
            MSHookFunction(textInitSym, (void *)&framezh_hook_text_init, &g_orig_swiftui_text_init);
        }
        void *toggleInitSym = dlsym(RTLD_DEFAULT, "$s7SwiftUI6ToggleVA2A4TextVRszrlE_4isOnACyAEGqd___AA7BindingVySbGtcSyRd__lufC");
        if (toggleInitSym) {
            MSHookFunction(toggleInitSym, (void *)&framezh_hook_toggle_init, &g_orig_swiftui_toggle_init);
        }
    }
}
