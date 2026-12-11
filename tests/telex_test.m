#import <Foundation/Foundation.h>
#import "../src/CDTelexEngine.h"

static NSString *TypeKeys(NSString *seq) {
    NSString *out = @"";
    for (NSUInteger i = 0; i < seq.length; i++) {
        NSString *k = [seq substringWithRange:NSMakeRange(i, 1)];
        out = [CDTelexEngine processKey:k onFullText:out];
    }
    return out;
}

static int gFailures = 0;
static void AssertEq(NSString *label, NSString *actual, NSString *expected) {
    if (![actual isEqualToString:expected]) {
        fprintf(stderr, "FAIL [%s]: expected '%s', got '%s'\n",
                label.UTF8String, expected.UTF8String, actual.UTF8String);
        gFailures++;
    } else {
        printf("PASS [%s]: %s\n", label.UTF8String, actual.UTF8String);
    }
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        AssertEq(@"viet",       TypeKeys(@"vieetj"),            @"việt");
        AssertEq(@"duong",      TypeKeys(@"dduwowngf"),         @"đường");
        AssertEq(@"duong_uo",   TypeKeys(@"dduowngf"),          @"đường");
        AssertEq(@"nhac_tre",   TypeKeys(@"nhacj trer"),        @"nhạc trẻ");
        AssertEq(@"chao_mung",  TypeKeys(@"chaof muwngf Di"),   @"chào mừng Di");
        AssertEq(@"lai_xe",     TypeKeys(@"lais xe ddeem"),     @"lái xe đêm");
        AssertEq(@"hoang_hon",  TypeKeys(@"hoangf hoon"),       @"hoàng hôn");
        AssertEq(@"undo_tone",  TypeKeys(@"buss"),              @"bus");
        AssertEq(@"remove_z",   TypeKeys(@"vieetjz"),           @"viêt");

        // Test 1-tap tone bar API
        AssertEq(@"1tap_sac",   [CDTelexEngine applyTone:CDVietnameseToneSac toFullText:@"nhac"],   @"nhác");
        AssertEq(@"1tap_nang",  [CDTelexEngine applyTone:CDVietnameseToneNang toFullText:@"nhac"],  @"nhạc");
        AssertEq(@"1tap_huyen", [CDTelexEngine applyTone:CDVietnameseToneHuyen toFullText:@"chao"], @"chào");
        AssertEq(@"1tap_clear", [CDTelexEngine applyTone:CDVietnameseToneNone toFullText:@"chào"],  @"chao");
    }
    if (gFailures > 0) {
        fprintf(stderr, "Total Telex test failures: %d\n", gFailures);
        return 1;
    }
    printf("All CDTelexEngine tests passed!\n");
    return 0;
}
