#import "CDTelexEngine.h"

typedef struct {
    unichar baseLower;
    unichar formsLower[6]; // none, sac, huyen, hoi, nga, nang
    unichar formsUpper[6];
    BOOL isModified;       // ă, â, ê, ô, ơ, ư
} CDVowelRow;

static const CDVowelRow kVowelTable[] = {
    { 'a', { 0x0061, 0x00E1, 0x00E0, 0x1EA3, 0x00E3, 0x1EA1 }, { 0x0041, 0x00C1, 0x00C0, 0x1EA2, 0x00C3, 0x1EA0 }, NO  }, // a
    { 0x0103, { 0x0103, 0x1EAF, 0x1EB1, 0x1EB3, 0x1EB5, 0x1EB7 }, { 0x0102, 0x1EAE, 0x1EB0, 0x1EB2, 0x1EB4, 0x1EB6 }, YES }, // ă
    { 0x00E2, { 0x00E2, 0x1EA5, 0x1EA7, 0x1EA9, 0x1EAB, 0x1EAD }, { 0x00C2, 0x1EA4, 0x1EA6, 0x1EA8, 0x1EAA, 0x1EAC }, YES }, // â
    { 'e', { 0x0065, 0x00E9, 0x00E8, 0x1EBB, 0x1EBD, 0x1EB9 }, { 0x0045, 0x00C9, 0x00C8, 0x1EBA, 0x1EBC, 0x1EB8 }, NO  }, // e
    { 0x00EA, { 0x00EA, 0x1EBF, 0x1EC1, 0x1EC3, 0x1EC5, 0x1EC7 }, { 0x00CA, 0x1EBE, 0x1EC0, 0x1EC2, 0x1EC4, 0x1EC6 }, YES }, // ê
    { 'i', { 0x0069, 0x00ED, 0x00EC, 0x1EC9, 0x0129, 0x1ECB }, { 0x0049, 0x00CD, 0x00CC, 0x1EC8, 0x0128, 0x1ECA }, NO  }, // i
    { 'o', { 0x006F, 0x00F3, 0x00F2, 0x1ECF, 0x00F5, 0x1ECD }, { 0x004F, 0x00D3, 0x00D2, 0x1ECE, 0x00D5, 0x1ECC }, NO  }, // o
    { 0x00F4, { 0x00F4, 0x1ED1, 0x1ED3, 0x1ED5, 0x1ED7, 0x1ED9 }, { 0x00D4, 0x1ED0, 0x1ED2, 0x1ED4, 0x1ED6, 0x1ED8 }, YES }, // ô
    { 0x01A1, { 0x01A1, 0x1EDB, 0x1EDD, 0x1EDF, 0x1EE1, 0x1EE3 }, { 0x01A0, 0x1EDA, 0x1EDC, 0x1EDE, 0x1EE0, 0x1EE2 }, YES }, // ơ
    { 'u', { 0x0075, 0x00FA, 0x00F9, 0x1EE7, 0x0169, 0x1EE5 }, { 0x0055, 0x00DA, 0x00D9, 0x1EE6, 0x0168, 0x1EE4 }, NO  }, // u
    { 0x01B0, { 0x01B0, 0x1EE9, 0x1EEB, 0x1EED, 0x1EEF, 0x1EF1 }, { 0x01AF, 0x1EE8, 0x1EEA, 0x1EEC, 0x1EEE, 0x1EF0 }, YES }, // ư
    { 'y', { 0x0079, 0x00FD, 0x1EF3, 0x1EF7, 0x1EF9, 0x1EF5 }, { 0x0059, 0x00DD, 0x1EF2, 0x1EF6, 0x1EF8, 0x1EF4 }, NO  }  // y
};

static const NSInteger kVowelRowCount = sizeof(kVowelTable) / sizeof(CDVowelRow);

static BOOL CDLookupVowel(unichar ch, NSInteger *outRow, CDVietnameseTone *outTone, BOOL *outIsUpper) {
    for (NSInteger r = 0; r < kVowelRowCount; r++) {
        for (NSInteger t = 0; t < 6; t++) {
            if (kVowelTable[r].formsLower[t] == ch) {
                if (outRow) *outRow = r;
                if (outTone) *outTone = (CDVietnameseTone)t;
                if (outIsUpper) *outIsUpper = NO;
                return YES;
            }
            if (kVowelTable[r].formsUpper[t] == ch) {
                if (outRow) *outRow = r;
                if (outTone) *outTone = (CDVietnameseTone)t;
                if (outIsUpper) *outIsUpper = YES;
                return YES;
            }
        }
    }
    return NO;
}

static unichar CDComposeVowel(NSInteger row, CDVietnameseTone tone, BOOL isUpper) {
    if (row < 0 || row >= kVowelRowCount) return 0;
    NSInteger t = (tone >= 0 && tone <= 5) ? tone : 0;
    return isUpper ? kVowelTable[row].formsUpper[t] : kVowelTable[row].formsLower[t];
}

static BOOL CDIsLetterChar(unichar c) {
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) return YES;
    if (c == 0x0111 || c == 0x0110) return YES; // đ / Đ
    return CDLookupVowel(c, NULL, NULL, NULL);
}

static NSInteger CDIndexForToneKey(unichar lowerKey) {
    switch (lowerKey) {
        case 's': return CDVietnameseToneSac;
        case 'f': return CDVietnameseToneHuyen;
        case 'r': return CDVietnameseToneHoi;
        case 'x': return CDVietnameseToneNga;
        case 'j': return CDVietnameseToneNang;
        case 'z': return CDVietnameseToneNone;
        default: return -1;
    }
}

@implementation CDTelexEngine

+ (NSRange)rangeOfLastWordInText:(NSString *)text {
    if (text.length == 0) return NSMakeRange(0, 0);
    NSInteger end = (NSInteger)text.length;
    NSInteger start = end;
    while (start > 0) {
        unichar ch = [text characterAtIndex:(NSUInteger)(start - 1)];
        if (CDIsLetterChar(ch)) {
            start--;
        } else {
            break;
        }
    }
    return NSMakeRange((NSUInteger)start, (NSUInteger)(end - start));
}

+ (NSInteger)findToneTargetIndexInChars:(unichar *)chars length:(NSInteger)len {
    NSMutableArray<NSNumber *> *vowelIndices = [NSMutableArray array];
    for (NSInteger i = 0; i < len; i++) {
        if (CDLookupVowel(chars[i], NULL, NULL, NULL)) {
            [vowelIndices addObject:@(i)];
        }
    }
    if (vowelIndices.count == 0) return NSNotFound;

    // Exclude 'u' in "qu" or 'i' in "gi" if followed by another vowel
    if (vowelIndices.count >= 2) {
        NSInteger firstIdx = vowelIndices[0].integerValue;
        NSInteger firstRow = -1;
        CDLookupVowel(chars[firstIdx], &firstRow, NULL, NULL);
        if (firstIdx > 0) {
            unichar prev = chars[firstIdx - 1];
            unichar prevLower = (prev >= 'A' && prev <= 'Z') ? (prev + 32) : prev;
            if ((prevLower == 'q' && kVowelTable[firstRow].baseLower == 'u') ||
                (prevLower == 'g' && kVowelTable[firstRow].baseLower == 'i')) {
                [vowelIndices removeObjectAtIndex:0];
            }
        }
    }

    if (vowelIndices.count == 1) {
        return vowelIndices[0].integerValue;
    }

    // Priority 1: modified vowels (ê, ô, ơ, ă, â, ư)
    // Special case: "ươ" -> always place tone on "ơ"
    for (NSInteger k = 0; k + 1 < (NSInteger)vowelIndices.count; k++) {
        NSInteger idx1 = vowelIndices[k].integerValue;
        NSInteger idx2 = vowelIndices[k + 1].integerValue;
        NSInteger r1 = -1, r2 = -1;
        CDLookupVowel(chars[idx1], &r1, NULL, NULL);
        CDLookupVowel(chars[idx2], &r2, NULL, NULL);
        if (kVowelTable[r1].baseLower == 0x01B0 && kVowelTable[r2].baseLower == 0x01A1) {
            return idx2;
        }
    }

    for (NSNumber *num in vowelIndices) {
        NSInteger idx = num.integerValue;
        NSInteger row = -1;
        CDLookupVowel(chars[idx], &row, NULL, NULL);
        if (kVowelTable[row].isModified) {
            return idx;
        }
    }

    // Priority 2: 3+ vowels -> middle vowel
    if (vowelIndices.count >= 3) {
        return vowelIndices[1].integerValue;
    }

    // Priority 3: 2 vowels
    NSInteger idx0 = vowelIndices[0].integerValue;
    NSInteger idx1 = vowelIndices[1].integerValue;
    BOOL hasFinalConsonant = (idx1 < len - 1);
    if (hasFinalConsonant) {
        return idx1;
    }

    NSInteger r0 = -1, r1 = -1;
    CDLookupVowel(chars[idx0], &r0, NULL, NULL);
    CDLookupVowel(chars[idx1], &r1, NULL, NULL);
    unichar b0 = kVowelTable[r0].baseLower;
    unichar b1 = kVowelTable[r1].baseLower;

    // oa, oe, uy -> modern standard places tone on 2nd vowel (hòa, khỏe, thủy)
    if ((b0 == 'o' && (b1 == 'a' || b1 == 'e')) || (b0 == 'u' && b1 == 'y')) {
        return idx1;
    }

    // Otherwise open diphthong (ai, ao, au, ay, eo, ia, iu, oi, ua, ui, uu...) -> 1st vowel
    return idx0;
}

+ (NSString *)stripToneFromWord:(NSString *)word {
    if (word.length == 0) return word;
    NSUInteger len = word.length;
    unichar *chars = (unichar *)malloc(sizeof(unichar) * len);
    [word getCharacters:chars range:NSMakeRange(0, len)];
    for (NSUInteger i = 0; i < len; i++) {
        NSInteger row = -1;
        BOOL isUpper = NO;
        if (CDLookupVowel(chars[i], &row, NULL, &isUpper)) {
            chars[i] = CDComposeVowel(row, CDVietnameseToneNone, isUpper);
        }
    }
    NSString *result = [NSString stringWithCharacters:chars length:len];
    free(chars);
    return result;
}

+ (NSString *)applyTone:(CDVietnameseTone)tone toWord:(NSString *)word forceReplace:(BOOL)forceReplace {
    if (word.length == 0) return word;
    NSUInteger len = word.length;
    unichar *chars = (unichar *)malloc(sizeof(unichar) * len);
    [word getCharacters:chars range:NSMakeRange(0, len)];

    // Find current tone in word
    CDVietnameseTone existingTone = CDVietnameseToneNone;
    for (NSUInteger i = 0; i < len; i++) {
        CDVietnameseTone t = CDVietnameseToneNone;
        if (CDLookupVowel(chars[i], NULL, &t, NULL) && t != CDVietnameseToneNone) {
            existingTone = t;
            break;
        }
    }

    // Strip existing tones first
    for (NSUInteger i = 0; i < len; i++) {
        NSInteger row = -1;
        BOOL isUpper = NO;
        if (CDLookupVowel(chars[i], &row, NULL, &isUpper)) {
            chars[i] = CDComposeVowel(row, CDVietnameseToneNone, isUpper);
        }
    }

    if (tone == CDVietnameseToneNone) {
        NSString *res = [NSString stringWithCharacters:chars length:len];
        free(chars);
        return res;
    }

    NSInteger target = [self findToneTargetIndexInChars:chars length:(NSInteger)len];
    if (target == NSNotFound) {
        free(chars);
        return word;
    }

    // If not forceReplace and the same tone was already active, toggle off (caller handles undo)
    if (!forceReplace && existingTone == tone) {
        NSString *res = [NSString stringWithCharacters:chars length:len];
        free(chars);
        return res;
    }

    NSInteger row = -1;
    BOOL isUpper = NO;
    CDLookupVowel(chars[target], &row, NULL, &isUpper);
    chars[target] = CDComposeVowel(row, tone, isUpper);

    NSString *result = [NSString stringWithCharacters:chars length:len];
    free(chars);
    return result;
}

+ (NSString *)rebalanceToneInChars:(unichar *)chars length:(NSInteger)len {
    CDVietnameseTone existingTone = CDVietnameseToneNone;
    for (NSInteger i = 0; i < len; i++) {
        CDVietnameseTone t = CDVietnameseToneNone;
        if (CDLookupVowel(chars[i], NULL, &t, NULL) && t != CDVietnameseToneNone) {
            existingTone = t;
            break;
        }
    }
    NSString *temp = [NSString stringWithCharacters:chars length:(NSUInteger)len];
    if (existingTone == CDVietnameseToneNone) {
        return temp;
    }
    return [self applyTone:existingTone toWord:temp forceReplace:YES];
}

+ (NSString *)processKey:(NSString *)key onWord:(NSString *)currentWord {
    if (key.length != 1) {
        return [currentWord ?: @"" stringByAppendingString:key ?: @""];
    }

    NSString *word = currentWord ?: @"";
    unichar k = [key characterAtIndex:0];
    if (!CDIsLetterChar(k)) {
        return [word stringByAppendingString:key];
    }
    BOOL kIsUpper = (k >= 'A' && k <= 'Z');
    unichar kl = kIsUpper ? (k + 32) : k;

    if (word.length == 0) {
        if (kl == 'w') {
            unichar uHorn = kIsUpper ? 0x01AF : 0x01B0; // Ư / ư
            return [NSString stringWithCharacters:&uHorn length:1];
        }
        return key;
    }

    NSUInteger len = word.length;
    unichar *chars = (unichar *)malloc(sizeof(unichar) * len);
    [word getCharacters:chars range:NSMakeRange(0, len)];

    // 1. Handle 'd' -> 'đ' (dd -> đ, đd -> dd)
    if (kl == 'd') {
        for (NSInteger i = (NSInteger)len - 1; i >= 0; i--) {
            if (chars[i] == 'd' || chars[i] == 'D') {
                BOOL up = (chars[i] == 'D');
                chars[i] = up ? 0x0110 : 0x0111;
                NSString *res = [NSString stringWithCharacters:chars length:len];
                free(chars);
                return res;
            }
            if (chars[i] == 0x0111 || chars[i] == 0x0110) {
                BOOL up = (chars[i] == 0x0110);
                chars[i] = up ? 'D' : 'd';
                NSString *res = [[NSString stringWithCharacters:chars length:len] stringByAppendingString:key];
                free(chars);
                return res;
            }
        }
    }

    // 2. Handle circumflex doubles: aa->â, ee->ê, oo->ô (and undo âa->aa, etc.)
    if (kl == 'a' || kl == 'e' || kl == 'o') {
        unichar targetBase = kl;
        unichar modifiedBase = (kl == 'a') ? 0x00E2 : ((kl == 'e') ? 0x00EA : 0x00F4);
        NSInteger modRow = -1, plainRow = -1;
        CDLookupVowel(modifiedBase, &modRow, NULL, NULL);
        CDLookupVowel(targetBase, &plainRow, NULL, NULL);

        for (NSInteger i = (NSInteger)len - 1; i >= 0; i--) {
            NSInteger row = -1;
            CDVietnameseTone tone = CDVietnameseToneNone;
            BOOL isUpper = NO;
            if (CDLookupVowel(chars[i], &row, &tone, &isUpper)) {
                if (row == plainRow) {
                    chars[i] = CDComposeVowel(modRow, tone, isUpper);
                    NSString *res = [self rebalanceToneInChars:chars length:(NSInteger)len];
                    free(chars);
                    return res;
                } else if (row == modRow) {
                    chars[i] = CDComposeVowel(plainRow, tone, isUpper);
                    NSString *res = [[NSString stringWithCharacters:chars length:len] stringByAppendingString:key];
                    free(chars);
                    return res;
                }
            }
        }
    }

    // 3. Handle 'w' -> ă, ơ, ư, and compound uo -> ươ
    if (kl == 'w') {
        // Check for "uo" pair first (e.g., duowng -> dương, nuowc -> nước)
        for (NSInteger i = (NSInteger)len - 2; i >= 0; i--) {
            NSInteger r1 = -1, r2 = -1;
            CDVietnameseTone t1 = CDVietnameseToneNone, t2 = CDVietnameseToneNone;
            BOOL u1 = NO, u2 = NO;
            if (CDLookupVowel(chars[i], &r1, &t1, &u1) && CDLookupVowel(chars[i + 1], &r2, &t2, &u2)) {
                if ((kVowelTable[r1].baseLower == 'u' || kVowelTable[r1].baseLower == 0x01B0) &&
                    kVowelTable[r2].baseLower == 'o') {
                    NSInteger uhRow = -1, ohRow = -1;
                    CDLookupVowel(0x01B0, &uhRow, NULL, NULL);
                    CDLookupVowel(0x01A1, &ohRow, NULL, NULL);
                    chars[i] = CDComposeVowel(uhRow, t1, u1);
                    chars[i + 1] = CDComposeVowel(ohRow, t2, u2);
                    NSString *res = [self rebalanceToneInChars:chars length:(NSInteger)len];
                    free(chars);
                    return res;
                }
            }
        }

        // Single vowel a->ă, o->ơ, u->ư (and undo if already modified)
        for (NSInteger i = (NSInteger)len - 1; i >= 0; i--) {
            NSInteger row = -1;
            CDVietnameseTone tone = CDVietnameseToneNone;
            BOOL isUpper = NO;
            if (CDLookupVowel(chars[i], &row, &tone, &isUpper)) {
                unichar b = kVowelTable[row].baseLower;
                unichar dest = 0;
                BOOL undo = NO;
                if (b == 'a') dest = 0x0103;      // ă
                else if (b == 'o') dest = 0x01A1; // ơ
                else if (b == 'u') dest = 0x01B0; // ư
                else if (b == 0x0103) { dest = 'a'; undo = YES; }
                else if (b == 0x01A1) { dest = 'o'; undo = YES; }
                else if (b == 0x01B0) { dest = 'u'; undo = YES; }

                if (dest != 0) {
                    NSInteger destRow = -1;
                    CDLookupVowel(dest, &destRow, NULL, NULL);
                    chars[i] = CDComposeVowel(destRow, tone, isUpper);
                    NSString *res = [self rebalanceToneInChars:chars length:(NSInteger)len];
                    free(chars);
                    return undo ? [res stringByAppendingString:key] : res;
                }
            }
        }

        // No a/o/u in word (e.g., "t" + "w" -> "tư")
        free(chars);
        unichar uHorn = kIsUpper ? 0x01AF : 0x01B0;
        return [word stringByAppendingString:[NSString stringWithCharacters:&uHorn length:1]];
    }

    // 4. Handle tone keys (s, f, r, x, j, z)
    NSInteger toneVal = CDIndexForToneKey(kl);
    if (toneVal >= 0) {
        // Check if word actually contains a vowel
        BOOL hasVowel = NO;
        CDVietnameseTone currentTone = CDVietnameseToneNone;
        for (NSUInteger i = 0; i < len; i++) {
            CDVietnameseTone t = CDVietnameseToneNone;
            if (CDLookupVowel(chars[i], NULL, &t, NULL)) {
                hasVowel = YES;
                if (t != CDVietnameseToneNone) currentTone = t;
            }
        }
        free(chars);

        if (!hasVowel) {
            return [word stringByAppendingString:key];
        }

        if (toneVal == CDVietnameseToneNone) {
            if (currentTone == CDVietnameseToneNone) {
                return [word stringByAppendingString:key];
            }
            return [self stripToneFromWord:word];
        }

        if (currentTone == (CDVietnameseTone)toneVal) {
            // Double-tap tone key undoes tone and inserts the raw letter (e.g. "buss" -> "bus")
            return [[self stripToneFromWord:word] stringByAppendingString:key];
        }
        return [self applyTone:(CDVietnameseTone)toneVal toWord:word forceReplace:YES];
    }

    // 5. Normal letter appended — rebalance existing tone position (e.g., "hoá" + "n" -> "hoán", "toá" + "n" -> "toán")
    NSString *appended = [word stringByAppendingString:key];
    NSUInteger newLen = appended.length;
    unichar *newChars = (unichar *)malloc(sizeof(unichar) * newLen);
    [appended getCharacters:newChars range:NSMakeRange(0, newLen)];
    NSString *rebalanced = [self rebalanceToneInChars:newChars length:(NSInteger)newLen];
    free(newChars);
    free(chars);
    return rebalanced;
}

+ (NSString *)processKey:(NSString *)key onFullText:(NSString *)text {
    NSString *src = text ?: @"";
    NSRange lastWordRange = [self rangeOfLastWordInText:src];
    NSString *prefix = [src substringToIndex:lastWordRange.location];
    NSString *lastWord = [src substringWithRange:lastWordRange];
    NSString *updatedWord = [self processKey:key onWord:lastWord];
    return [prefix stringByAppendingString:updatedWord];
}

+ (NSString *)applyTone:(CDVietnameseTone)tone toFullText:(NSString *)text {
    NSString *src = text ?: @"";
    NSRange lastWordRange = [self rangeOfLastWordInText:src];
    if (lastWordRange.length == 0) return src;
    NSString *prefix = [src substringToIndex:lastWordRange.location];
    NSString *lastWord = [src substringWithRange:lastWordRange];
    NSString *updatedWord = [self applyTone:tone toWord:lastWord forceReplace:YES];
    return [prefix stringByAppendingString:updatedWord];
}

@end
