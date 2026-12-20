#import "TPSpecItem.h"

static NSString *TPStr(id v) {
    return [v isKindOfClass:[NSString class]] ? (NSString *)v : nil;
}

static NSString *TPStringOf(id v) {
    if ([v isKindOfClass:[NSString class]]) {
        return (NSString *)v;
    }
    if ([v isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)v stringValue];
    }
    return @"";
}

static NSError *TPSpecError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"com.qwenwork.tweaksettings" code:code userInfo:@{NSLocalizedDescriptionKey: message ?: @"设置面板无法解析"}];
}

@implementation TPSpecItem

+ (NSArray<TPSpecItem *> *)itemsFromArray:(NSArray *)rawItems fallbackDomain:(NSString *)fallbackDomain error:(NSError **)error {
    if (![rawItems isKindOfClass:[NSArray class]]) {
        if (error) *error = TPSpecError(62, @"设置面板里没有可显示的选项");
        return nil;
    }
    NSMutableArray<TPSpecItem *> *result = [NSMutableArray array];
    BOOL anyRow = NO;
    for (id obj in rawItems) {
        if (![obj isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSDictionary *d = (NSDictionary *)obj;
        TPSpecItem *it = [[TPSpecItem alloc] init];
        NSString *cell = TPStr([d objectForKey:@"cell"]);
        if (cell.length == 0) {
            cell = TPStr([d objectForKey:@"itemType"]);
        }
        it.cell = cell ?: @"";
        it.label = TPStr([d objectForKey:@"label"]);
        it.footerText = TPStr([d objectForKey:@"footerText"]);
        it.prefKey = TPStr([d objectForKey:@"key"]);
        it.domain = TPStr([d objectForKey:@"defaults"]);
        if (it.domain.length == 0) {
            it.domain = fallbackDomain;
        }
        it.defaultValue = [d objectForKey:@"default"];
        id vv = [d objectForKey:@"validValues"];
        if ([vv isKindOfClass:[NSArray class]]) {
            it.validValues = (NSArray *)vv;
        }
        id vt = [d objectForKey:@"validTitles"];
        if ([vt isKindOfClass:[NSArray class]]) {
            it.validTitles = (NSArray *)vt;
        }
        it.placeholder = TPStr([d objectForKey:@"placeholder"]);
        it.action = TPStr([d objectForKey:@"action"]);
        id mn = [d objectForKey:@"min"];
        id mx = [d objectForKey:@"max"];
        if ([mn isKindOfClass:[NSNumber class]] && [mx isKindOfClass:[NSNumber class]]) {
            it.minValue = [(NSNumber *)mn doubleValue];
            it.maxValue = [(NSNumber *)mx doubleValue];
            it.hasMinMax = it.maxValue > it.minValue;
        }
        it.isGroup = [it.cell isEqualToString:@"PSGroupCell"];

        if (it.isGroup) {
            [result addObject:it];
            continue;
        }
        BOOL hasKey = it.prefKey.length > 0 && it.domain.length > 0;
        BOOL supported = NO;
        if ([it.cell isEqualToString:@"PSSwitchCell"] || [it.cell isEqualToString:@"PSSliderCell"]) {
            supported = hasKey;
        } else if ([it.cell isEqualToString:@"PSListItemsController"] || [it.cell isEqualToString:@"PSLinkListCell"] || [it.cell isEqualToString:@"PSRadioListCell"]) {
            supported = hasKey && it.validValues.count > 0;
        } else if ([it.cell isEqualToString:@"PSTextFieldCell"] || [it.cell isEqualToString:@"PSEditTextCell"] || [it.cell isEqualToString:@"PSTextFieldSpecifier"]) {
            supported = hasKey;
        } else if ([it.cell isEqualToString:@"PSButtonCell"]) {
            supported = it.label.length > 0;
        }
        if (supported) {
            [result addObject:it];
            anyRow = YES;
        }
        // Other cell types (nested pages, custom cells, ...) are skipped so the rest of the page still works.
    }
    if (!anyRow) {
        if (error) *error = TPSpecError(63, @"这个设置面板里没有可显示的开关或选项");
        return nil;
    }
    return result;
}

+ (NSArray<TPSpecItem *> *)itemsFromPlistAtPath:(NSString *)path fallbackDomain:(NSString *)fallbackDomain title:(NSString **)outTitle error:(NSError **)error {
    NSData *data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    if (data == nil) {
        if (error) *error = TPSpecError(60, @"读取设置面板文件失败");
        return nil;
    }
    id root = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
    if (root == nil) {
        if (error) *error = TPSpecError(61, @"设置面板文件格式不正确");
        return nil;
    }
    NSArray *rawItems = nil;
    if ([root isKindOfClass:[NSArray class]]) {
        rawItems = (NSArray *)root;
    } else if ([root isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)root;
        NSString *title = TPStr([dict objectForKey:@"title"]);
        if (title.length > 0 && outTitle != NULL) {
            *outTitle = title;
        }
        id items = [dict objectForKey:@"items"];
        if ([items isKindOfClass:[NSArray class]]) {
            rawItems = (NSArray *)items;
        }
    }
    if (rawItems == nil) {
        if (error) *error = TPSpecError(62, @"设置面板里没有可显示的选项（缺少 items）");
        return nil;
    }
    return [self itemsFromArray:rawItems fallbackDomain:fallbackDomain error:error];
}

- (id)currentValue {
    id v = nil;
    if (self.domain.length > 0 && self.prefKey.length > 0) {
        CFPreferencesAppSynchronize((__bridge CFStringRef)self.domain);
        CFPropertyListRef raw = CFPreferencesCopyAppValue((__bridge CFStringRef)self.prefKey, (__bridge CFStringRef)self.domain);
        if (raw != NULL) {
            v = (__bridge_transfer id)raw;
        }
    }
    return v ?: self.defaultValue;
}

- (void)writeValue:(id)value {
    if (self.domain.length == 0 || self.prefKey.length == 0 || value == nil) {
        return;
    }
    CFPreferencesSetAppValue((__bridge CFStringRef)self.prefKey, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)self.domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)self.domain);
}

- (BOOL)currentBoolValue {
    id v = [self currentValue];
    if ([v isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)v boolValue];
    }
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = [(NSString *)v lowercaseString];
        return [s isEqualToString:@"1"] || [s isEqualToString:@"yes"] || [s isEqualToString:@"true"];
    }
    return NO;
}

- (NSString *)currentStringValue {
    return TPStringOf([self currentValue]);
}

- (double)currentDoubleValue {
    id v = [self currentValue];
    if ([v isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)v doubleValue];
    }
    if ([v isKindOfClass:[NSString class]]) {
        return [(NSString *)v doubleValue];
    }
    return 0.0;
}

- (NSArray<NSString *> *)choiceTitles {
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSUInteger n = self.validValues.count;
    for (NSUInteger i = 0; i < n; i++) {
        NSString *t = nil;
        if (i < self.validTitles.count) {
            t = TPStringOf(self.validTitles[i]);
        }
        if (t.length == 0) {
            t = TPStringOf(self.validValues[i]);
        }
        [titles addObject:t];
    }
    return titles;
}

- (NSString *)currentChoiceTitle {
    NSString *cur = [self currentStringValue];
    NSArray *values = self.validValues;
    NSArray<NSString *> *titles = [self choiceTitles];
    for (NSUInteger i = 0; i < values.count; i++) {
        if ([TPStringOf(values[i]) isEqualToString:cur]) {
            return i < titles.count ? titles[i] : cur;
        }
    }
    return cur;
}

@end
