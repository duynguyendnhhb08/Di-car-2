#import <Foundation/Foundation.h>

@interface CDPrefsStorage : NSObject
+ (NSDictionary *)loadAll;
+ (id)valueForKey:(NSString *)key defaultValue:(id)fallback;
+ (void)setValue:(id)value forKey:(NSString *)key;
+ (void)resetToDefaults;
+ (void)postDarwinNotification:(NSString *)name;
@end
