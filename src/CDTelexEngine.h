#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, CDVietnameseTone) {
    CDVietnameseToneNone = 0,   // Không dấu / Xóa dấu (z)
    CDVietnameseToneSac = 1,    // Sắc (s) - á
    CDVietnameseToneHuyen = 2,  // Huyền (f) - à
    CDVietnameseToneHoi = 3,    // Hỏi (r) - ả
    CDVietnameseToneNga = 4,    // Ngã (x) - ã
    CDVietnameseToneNang = 5    // Nặng (j) - ạ
};

@interface CDTelexEngine : NSObject

/// Process a newly typed single character against the current word before cursor using Telex rules.
/// Returns the updated word (replacing the current word).
+ (NSString *)processKey:(NSString *)key onWord:(NSString *)currentWord;

/// Apply or toggle a 1-tap Vietnamese tone mark on the current word (used by Thanh dấu 1 chạm).
/// If forceReplace is YES, replaces existing tone with `tone` (or strips tone when CDVietnameseToneNone).
+ (NSString *)applyTone:(CDVietnameseTone)tone toWord:(NSString *)word forceReplace:(BOOL)forceReplace;

/// Strip all Vietnamese tone marks from a word while keeping vowel shapes (ă, â, ê, ô, ơ, ư, đ).
+ (NSString *)stripToneFromWord:(NSString *)word;

/// Helper to extract the trailing Vietnamese word from a full input string.
+ (NSRange)rangeOfLastWordInText:(NSString *)text;

/// High-level helper: feed a key into an entire text string (at end) and return updated text.
+ (NSString *)processKey:(NSString *)key onFullText:(NSString *)text;

/// High-level helper: apply 1-tap tone to the last word of full text.
+ (NSString *)applyTone:(CDVietnameseTone)tone toFullText:(NSString *)text;

@end
