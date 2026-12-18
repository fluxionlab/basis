#import "BasisUITextParagraph.h"

#include <math.h>
#include <stdlib.h>

static void releaseParagraphPartial(BasisUICoreTextParagraph *p) {
    if (p == NULL) {
        return;
    }
    if (p->lines != NULL) {
        CFRelease(p->lines);
        p->lines = NULL;
    }
    if (p->lineStrings != NULL) {
        CFRelease(p->lineStrings);
        p->lineStrings = NULL;
    }
    if (p->attrStrings != NULL) {
        CFRelease(p->attrStrings);
        p->attrStrings = NULL;
    }
    free(p->lineBaselines);
    p->lineBaselines = NULL;
    free(p->lineWidths);
    p->lineWidths = NULL;
    free(p);
}

static UIFontWeight uiFontWeightFromNumeric(int32_t weight) {
    if (weight >= 700) {
        return UIFontWeightBold;
    }
    if (weight >= 600) {
        return UIFontWeightSemibold;
    }
    if (weight >= 500) {
        return UIFontWeightMedium;
    }
    return UIFontWeightRegular;
}

static NSArray<NSString *> *splitHardNewlineSegments(NSString *text) {
    NSMutableArray<NSString *> *segments = [NSMutableArray array];
    NSUInteger len = text.length;
    NSUInteger segStart = 0U;
    NSUInteger i = 0U;
    while (i < len) {
        unichar ch = [text characterAtIndex:i];
        NSUInteger breakLen = 0U;
        if (ch == '\r' && (i + 1U) < len && [text characterAtIndex:(i + 1U)] == '\n') {
            breakLen = 2U;
        } else if (ch == '\r' || ch == '\n' || ch == 0x2028 || ch == 0x2029) {
            breakLen = 1U;
        }
        if (breakLen > 0U) {
            [segments addObject:[text substringWithRange:NSMakeRange(segStart, i - segStart)]];
            i += breakLen;
            segStart = i;
        } else {
            i += 1U;
        }
    }
    // Always append trailing segment (preserves trailing empty line e.g. "A\nB\n" -> 3 lines).
    [segments addObject:[text substringWithRange:NSMakeRange(segStart, len - segStart)]];
    return segments;
}

static CTLineRef createManualEllipsizedLine(
    NSString *remaining,
    NSDictionary<NSAttributedStringKey, id> *attrs,
    double maxWidth,
    CFMutableArrayRef attrStrings,
    NSString * _Nonnull * _Nullable outText) {
    NSString *ellipsisStr = @"\u2026";
    NSUInteger bestEnd = 0U;
    NSUInteger pos = 0U;
    NSUInteger remLen = remaining.length;
    while (pos < remLen) {
        NSRange cluster = [remaining rangeOfComposedCharacterSequenceAtIndex:pos];
        NSUInteger nextEnd = NSMaxRange(cluster);
        if (nextEnd <= pos) {
            nextEnd = pos + 1U;
        }
        NSString *candidate = [[remaining substringToIndex:nextEnd] stringByAppendingString:ellipsisStr];
        NSAttributedString *candAttr = [[NSAttributedString alloc] initWithString:candidate attributes:attrs];
        CTLineRef candLine = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)candAttr);
        if (candLine == NULL) {
            break;
        }
        double w = CTLineGetTypographicBounds(candLine, NULL, NULL, NULL);
        CFRelease(candLine);
        if (isfinite(w) && w <= maxWidth) {
            bestEnd = nextEnd;
            pos = nextEnd;
        } else {
            break;
        }
    }
    NSString *finalStr =
        (bestEnd > 0U)
            ? [[remaining substringToIndex:bestEnd] stringByAppendingString:ellipsisStr]
            : ellipsisStr;
    NSAttributedString *finalAttr = [[NSAttributedString alloc] initWithString:finalStr attributes:attrs];
    CFArrayAppendValue(attrStrings, (__bridge CFAttributedStringRef)finalAttr);
    if (outText != NULL) {
        *outText = finalStr;
    }
    return CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)finalAttr);
}

static CTLineRef createTruncatedLineWithEllipsis(
    NSString *remaining,
    NSDictionary<NSAttributedStringKey, id> *attrs,
    BOOL hasMaxWidth,
    double maxWidth,
    BOOL forceAppendEllipsis,
    CFMutableArrayRef attrStrings,
    NSString * _Nonnull * _Nullable outText) {
    NSString *ellipsisStr = @"\u2026";
    NSAttributedString *tokenAttr =
        [[NSAttributedString alloc] initWithString:ellipsisStr attributes:attrs];
    if (!hasMaxWidth || maxWidth <= 0.0) {
        NSString *combined = [remaining stringByAppendingString:ellipsisStr];
        NSAttributedString *combAttr =
            [[NSAttributedString alloc] initWithString:combined attributes:attrs];
        CFArrayAppendValue(attrStrings, (__bridge CFAttributedStringRef)combAttr);
        if (outText != NULL) {
            *outText = combined;
        }
        return CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)combAttr);
    }

    NSString *sourceStr = forceAppendEllipsis
                              ? [remaining stringByAppendingString:ellipsisStr]
                              : remaining;
    NSAttributedString *fullAttr =
        [[NSAttributedString alloc] initWithString:sourceStr attributes:attrs];
    CFArrayAppendValue(attrStrings, (__bridge CFAttributedStringRef)fullAttr);
    CTLineRef fullLine = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)fullAttr);
    if (fullLine == NULL) {
        return createManualEllipsizedLine(remaining, attrs, maxWidth, attrStrings, outText);
    }

    double fullW = CTLineGetTypographicBounds(fullLine, NULL, NULL, NULL);
    if (forceAppendEllipsis && isfinite(fullW) && fullW <= maxWidth) {
        if (outText != NULL) {
            *outText = sourceStr;
        }
        return fullLine;
    }

    CTLineRef tokenLine =
        CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)tokenAttr);
    CTLineRef truncated = NULL;
    if (tokenLine != NULL) {
        truncated = CTLineCreateTruncatedLine(fullLine, maxWidth, kCTLineTruncationEnd, tokenLine);
        CFRelease(tokenLine);
    }
    CFRelease(fullLine);

    if (truncated != NULL) {
        if (outText != NULL) {
            *outText = [remaining stringByAppendingString:ellipsisStr];
        }
        return truncated;
    }
    // Fallback per R-03 when CTLineCreateTruncatedLine returns NULL (e.g., ultra-narrow maxWidth).
    return createManualEllipsizedLine(remaining, attrs, maxWidth, attrStrings, outText);
}

static BOOL appendEmittedLine(
    BasisUICoreTextParagraph *p,
    size_t *cap,
    CTLineRef line,
    NSString *lineText,
    CGFloat fallbackAscent,
    CGFloat fallbackLineHeight,
    double *maxLineW,
    double *totalH,
    double *firstBase,
    double *lastBase) {
    CGFloat ascent = 0.0;
    CGFloat descent = 0.0;
    CGFloat leading = 0.0;
    double lineW = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
    if (!isfinite(lineW) || lineW < 0.0) {
        lineW = 0.0;
    }
    CGFloat lineAscent = (ascent > 0.0) ? ceil(ascent) : fallbackAscent;
    CGFloat lineHeight = ceil(ascent + descent + leading);
    if (lineHeight < 1.0) {
        lineHeight = fallbackLineHeight;
    }

    int32_t count = p->lineCount;
    if ((size_t)count == *cap) {
        size_t nextCap = (*cap == 0U) ? 4U : (*cap * 2U);
        CGFloat *grownBase = (CGFloat *)realloc(p->lineBaselines, nextCap * sizeof(CGFloat));
        if (grownBase == NULL) {
            return NO;
        }
        p->lineBaselines = grownBase;
        CGFloat *grownWidths = (CGFloat *)realloc(p->lineWidths, nextCap * sizeof(CGFloat));
        if (grownWidths == NULL) {
            return NO;
        }
        p->lineWidths = grownWidths;
        *cap = nextCap;
    }

    CFArrayAppendValue(p->lines, line);
    CFArrayAppendValue(p->lineStrings, (__bridge CFStringRef)(lineText ?: @""));

    double baselineY = *totalH + (double)lineAscent;
    p->lineBaselines[count] = (CGFloat)baselineY;
    p->lineWidths[count] = (CGFloat)lineW;
    if (count == 0) {
        *firstBase = baselineY;
    }
    *lastBase = baselineY;
    if (lineW > *maxLineW) {
        *maxLineW = lineW;
    }
    *totalH += (double)lineHeight;
    p->lineCount = count + 1;
    return YES;
}

BasisUICoreTextParagraph *BasisUICoreTextParagraphCreateStyled(
    const uint16_t *utf16,
    int32_t utf16Len,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth,
    int32_t fontWeight,
    int32_t textAlign,
    int32_t maxLines,
    BOOL ellipsis) {
    if (utf16Len < 0 || !isfinite(fontSize) || fontSize <= 0.0) {
        return NULL;
    }
    if (hasMaxWidth && (!isfinite(maxWidth) || maxWidth < 0.0)) {
        return NULL;
    }

    BasisUICoreTextParagraph *p =
        (BasisUICoreTextParagraph *)calloc(1, sizeof(BasisUICoreTextParagraph));
    if (p == NULL) {
        return NULL;
    }
    p->fontSize = fontSize;
    p->fontWeight = (fontWeight > 0) ? fontWeight : 400;
    p->textAlign = (textAlign >= 0 && textAlign <= 2) ? textAlign : 0;
    p->maxLines = (maxLines > 0) ? maxLines : 0;
    p->ellipsis = ellipsis;
    p->truncated = NO;

    // Copy borrowed UTF-16 code units synchronously into an owned NSString.
    NSString *text = (utf16Len > 0 && utf16 != NULL)
                         ? [[NSString alloc] initWithCharacters:utf16 length:(NSUInteger)utf16Len]
                         : @"";
    if (text == nil) {
        free(p);
        return NULL;
    }

    UIFont *font =
        [UIFont systemFontOfSize:(CGFloat)fontSize weight:uiFontWeightFromNumeric(p->fontWeight)];
    NSDictionary<NSAttributedStringKey, id> *attrs = @{
        NSFontAttributeName : font,
        (__bridge NSString *)kCTForegroundColorFromContextAttributeName : @YES,
    };

    p->attrStrings = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    p->lines = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    p->lineStrings = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    if (p->attrStrings == NULL || p->lines == NULL || p->lineStrings == NULL) {
        releaseParagraphPartial(p);
        return NULL;
    }

    size_t cap = 4U;
    p->lineBaselines = (CGFloat *)malloc(cap * sizeof(CGFloat));
    p->lineWidths = (CGFloat *)malloc(cap * sizeof(CGFloat));
    if (p->lineBaselines == NULL || p->lineWidths == NULL) {
        releaseParagraphPartial(p);
        return NULL;
    }

    CGFloat fallbackAscent = ceil(font.ascender > 0.0 ? font.ascender : (CGFloat)fontSize);
    CGFloat fallbackLineHeight =
        ceil(font.lineHeight > 0.0 ? font.lineHeight : (CGFloat)(fontSize * 1.25));

    NSArray<NSString *> *segments = splitHardNewlineSegments(text);
    NSUInteger segCount = segments.count;
    int32_t limitLines = p->maxLines;

    double maxLineW = 0.0;
    double totalH = 0.0;
    double firstBase = 0.0;
    double lastBase = 0.0;
    BOOL reachedLimit = NO;

    for (NSUInteger segIdx = 0U; segIdx < segCount && !reachedLimit; segIdx++) {
        NSString *seg = segments[segIdx];
        BOOL hasMoreSegs = (segIdx + 1U) < segCount;

        if (seg.length == 0U) {
            BOOL isLastAllowed = (limitLines > 0 && (p->lineCount + 1) == limitLines);
            BOOL isOverflow = isLastAllowed && hasMoreSegs;
            NSString *lineStr = @"";
            CTLineRef line = NULL;
            if (isOverflow) {
                p->truncated = YES;
                reachedLimit = YES;
                if (ellipsis) {
                    line = createTruncatedLineWithEllipsis(
                        @"", attrs, hasMaxWidth, maxWidth, YES, p->attrStrings, &lineStr);
                }
            }
            if (line == NULL) {
                NSAttributedString *emptyAttr =
                    [[NSAttributedString alloc] initWithString:@"" attributes:attrs];
                CFArrayAppendValue(p->attrStrings, (__bridge CFAttributedStringRef)emptyAttr);
                line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)emptyAttr);
                lineStr = @"";
            }
            if (line == NULL) {
                releaseParagraphPartial(p);
                return NULL;
            }
            BOOL appended = appendEmittedLine(
                p,
                &cap,
                line,
                lineStr,
                fallbackAscent,
                fallbackLineHeight,
                &maxLineW,
                &totalH,
                &firstBase,
                &lastBase);
            CFRelease(line);
            if (!appended) {
                releaseParagraphPartial(p);
                return NULL;
            }
            continue;
        }

        NSAttributedString *segAttr =
            [[NSAttributedString alloc] initWithString:seg attributes:attrs];
        CFArrayAppendValue(p->attrStrings, (__bridge CFAttributedStringRef)segAttr);
        CTTypesetterRef typesetter =
            CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)segAttr);
        if (typesetter == NULL) {
            releaseParagraphPartial(p);
            return NULL;
        }

        CFIndex segLen = (CFIndex)seg.length;
        CFIndex pos = 0;

        while (pos < segLen && !reachedLimit) {
            CFIndex stepLen = segLen - pos;
            if (hasMaxWidth && maxWidth > 0.0) {
                CFIndex suggested = CTTypesetterSuggestLineBreak(typesetter, pos, maxWidth);
                if (suggested <= 0) {
                    // Advance by full composed character sequence (grapheme cluster), never splitting surrogates.
                    NSRange cluster = [seg rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)pos];
                    stepLen = (cluster.length > 0U) ? (CFIndex)cluster.length : 1;
                } else {
                    stepLen = suggested;
                    if (pos + stepLen > segLen) {
                        stepLen = segLen - pos;
                    }
                    // Guard against CTTypesetter returning a break inside a composed character sequence.
                    CFIndex endIdx = pos + stepLen;
                    if (endIdx < segLen) {
                        NSRange boundary =
                            [seg rangeOfComposedCharacterSequenceAtIndex:(NSUInteger)endIdx];
                        if (boundary.location < (NSUInteger)endIdx) {
                            stepLen = (CFIndex)NSMaxRange(boundary) - pos;
                        }
                    }
                }
                if (pos + stepLen > segLen) {
                    stepLen = segLen - pos;
                }
            }

            BOOL isLastAllowed = (limitLines > 0 && (p->lineCount + 1) == limitLines);
            BOOL hasMoreInSeg = (pos + stepLen < segLen);
            BOOL isOverflow = isLastAllowed && (hasMoreInSeg || hasMoreSegs);

            CTLineRef line = NULL;
            NSString *lineStr = @"";
            if (isOverflow) {
                p->truncated = YES;
                reachedLimit = YES;
                if (ellipsis) {
                    NSString *remaining = [seg substringFromIndex:(NSUInteger)pos];
                    line = createTruncatedLineWithEllipsis(
                        remaining,
                        attrs,
                        hasMaxWidth,
                        maxWidth,
                        !hasMoreInSeg,
                        p->attrStrings,
                        &lineStr);
                } else {
                    line = CTTypesetterCreateLine(typesetter, CFRangeMake(pos, stepLen));
                    lineStr = [seg substringWithRange:NSMakeRange((NSUInteger)pos, (NSUInteger)stepLen)];
                }
            } else {
                line = CTTypesetterCreateLine(typesetter, CFRangeMake(pos, stepLen));
                lineStr = [seg substringWithRange:NSMakeRange((NSUInteger)pos, (NSUInteger)stepLen)];
            }

            if (line == NULL) {
                CFRelease(typesetter);
                releaseParagraphPartial(p);
                return NULL;
            }
            BOOL appended = appendEmittedLine(
                p,
                &cap,
                line,
                lineStr,
                fallbackAscent,
                fallbackLineHeight,
                &maxLineW,
                &totalH,
                &firstBase,
                &lastBase);
            CFRelease(line);
            if (!appended) {
                CFRelease(typesetter);
                releaseParagraphPartial(p);
                return NULL;
            }
            pos += stepLen;
        }

        CFRelease(typesetter);
    }

    p->width = ceil(maxLineW * 100.0) / 100.0;
    p->height = totalH;
    p->firstBaseline = firstBase;
    p->lastBaseline = lastBase;
    return p;
}

BasisUICoreTextParagraph *BasisUICoreTextParagraphCreate(
    const uint16_t *utf16,
    int32_t utf16Len,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth) {
    return BasisUICoreTextParagraphCreateStyled(
        utf16, utf16Len, fontSize, hasMaxWidth, maxWidth, 400, 0, 0, NO);
}

void BasisUICoreTextParagraphDestroy(BasisUICoreTextParagraph *paragraph) {
    releaseParagraphPartial(paragraph);
}

void BasisUICoreTextParagraphDrawInWidth(
    BasisUICoreTextParagraph *paragraph,
    CGContextRef context,
    CGPoint origin,
    CGFloat containerWidth,
    UIColor *textColor) {
    if (paragraph == NULL || paragraph->lines == NULL || context == NULL) {
        return;
    }
    CGContextSaveGState(context);
    CGContextSetTextMatrix(context, CGAffineTransformIdentity);
    CGContextSetFillColorWithColor(context, textColor.CGColor);

    CGFloat alignW = (containerWidth > 0.0) ? containerWidth : (CGFloat)paragraph->width;
    CFIndex count = CFArrayGetCount(paragraph->lines);
    for (CFIndex i = 0; i < count; i++) {
        CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(paragraph->lines, i);
        CGFloat baselineY = origin.y + paragraph->lineBaselines[i];
        CGFloat lineW = (paragraph->lineWidths != NULL) ? paragraph->lineWidths[i] : 0.0;
        CGFloat offsetX = 0.0;
        if (paragraph->textAlign == 1) {
            CGFloat dx = (alignW - lineW) * 0.5;
            offsetX = (dx > 0.0) ? dx : 0.0;
        } else if (paragraph->textAlign == 2) {
            CGFloat dx = alignW - lineW;
            offsetX = (dx > 0.0) ? dx : 0.0;
        }
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, origin.x + offsetX, baselineY);
        CGContextScaleCTM(context, 1.0, -1.0);
        CGContextSetTextPosition(context, 0.0, 0.0);
        CTLineDraw(line, context);
        CGContextRestoreGState(context);
    }

    CGContextRestoreGState(context);
    paragraph->drawCount += 1;
}

void BasisUICoreTextParagraphDraw(
    BasisUICoreTextParagraph *paragraph,
    CGContextRef context,
    CGPoint origin,
    UIColor *textColor) {
    BasisUICoreTextParagraphDrawInWidth(
        paragraph, context, origin, (paragraph != NULL) ? (CGFloat)paragraph->width : 0.0, textColor);
}
