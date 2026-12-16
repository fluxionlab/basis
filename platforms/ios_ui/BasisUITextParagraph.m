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
    if (p->attrString != NULL) {
        CFRelease(p->attrString);
        p->attrString = NULL;
    }
    free(p->lineBaselines);
    p->lineBaselines = NULL;
    free(p);
}

BasisUICoreTextParagraph *BasisUICoreTextParagraphCreate(
    const uint16_t *utf16,
    int32_t utf16Len,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth) {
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

    // Copy borrowed UTF-16 code units synchronously into an owned NSString.
    NSString *text = (utf16Len > 0 && utf16 != NULL)
                         ? [[NSString alloc] initWithCharacters:utf16 length:(NSUInteger)utf16Len]
                         : @"";
    if (text == nil) {
        free(p);
        return NULL;
    }

    UIFont *font = [UIFont systemFontOfSize:(CGFloat)fontSize];
    NSDictionary<NSAttributedStringKey, id> *attrs = @{
        NSFontAttributeName : font,
        (__bridge NSString *)kCTForegroundColorFromContextAttributeName : @YES,
    };
    NSAttributedString *attributed = [[NSAttributedString alloc] initWithString:text attributes:attrs];
    p->attrString = (CFAttributedStringRef)CFBridgingRetain(attributed);
    p->lines = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    if (p->attrString == NULL || p->lines == NULL) {
        releaseParagraphPartial(p);
        return NULL;
    }

    CGFloat fallbackAscent = ceil(font.ascender > 0.0 ? font.ascender : (CGFloat)fontSize);
    CGFloat fallbackLineHeight =
        ceil(font.lineHeight > 0.0 ? font.lineHeight : (CGFloat)(fontSize * 1.25));

    if (utf16Len == 0) {
        CTLineRef emptyLine = CTLineCreateWithAttributedString(p->attrString);
        if (emptyLine == NULL) {
            releaseParagraphPartial(p);
            return NULL;
        }
        CFArrayAppendValue(p->lines, emptyLine);
        CFRelease(emptyLine);
        p->lineBaselines = (CGFloat *)malloc(sizeof(CGFloat));
        if (p->lineBaselines == NULL) {
            releaseParagraphPartial(p);
            return NULL;
        }
        p->lineBaselines[0] = fallbackAscent;
        p->lineCount = 1;
        p->width = 0.0;
        p->height = (double)fallbackLineHeight;
        p->firstBaseline = (double)fallbackAscent;
        p->lastBaseline = (double)fallbackAscent;
        return p;
    }

    CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString(p->attrString);
    if (typesetter == NULL) {
        releaseParagraphPartial(p);
        return NULL;
    }

    CFIndex totalLen = CFAttributedStringGetLength(p->attrString);
    CFIndex start = 0;
    size_t cap = 4;
    p->lineBaselines = (CGFloat *)malloc(cap * sizeof(CGFloat));
    if (p->lineBaselines == NULL) {
        CFRelease(typesetter);
        releaseParagraphPartial(p);
        return NULL;
    }

    double maxLineW = 0.0;
    double totalH = 0.0;
    double firstBase = 0.0;
    double lastBase = 0.0;
    int32_t count = 0;

    while (start < totalLen) {
        CFIndex segLen = totalLen - start;
        if (hasMaxWidth && maxWidth > 0.0) {
            CFIndex suggested = CTTypesetterSuggestLineBreak(typesetter, start, maxWidth);
            segLen = (suggested > 0) ? suggested : 1;
            if (start + segLen > totalLen) {
                segLen = totalLen - start;
            }
        }
        CTLineRef line = CTTypesetterCreateLine(typesetter, CFRangeMake(start, segLen));
        if (line == NULL) {
            CFRelease(typesetter);
            releaseParagraphPartial(p);
            return NULL;
        }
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

        if ((size_t)count == cap) {
            size_t nextCap = cap * 2;
            CGFloat *grown = (CGFloat *)realloc(p->lineBaselines, nextCap * sizeof(CGFloat));
            if (grown == NULL) {
                CFRelease(line);
                CFRelease(typesetter);
                releaseParagraphPartial(p);
                return NULL;
            }
            p->lineBaselines = grown;
            cap = nextCap;
        }

        CFArrayAppendValue(p->lines, line);
        CFRelease(line);

        double baselineY = totalH + (double)lineAscent;
        p->lineBaselines[count] = (CGFloat)baselineY;
        if (count == 0) {
            firstBase = baselineY;
        }
        lastBase = baselineY;
        if (lineW > maxLineW) {
            maxLineW = lineW;
        }
        totalH += (double)lineHeight;
        count += 1;
        start += segLen;
    }

    CFRelease(typesetter);

    p->lineCount = count;
    p->width = ceil(maxLineW * 100.0) / 100.0;
    p->height = totalH;
    p->firstBaseline = firstBase;
    p->lastBaseline = lastBase;
    return p;
}

void BasisUICoreTextParagraphDestroy(BasisUICoreTextParagraph *paragraph) {
    releaseParagraphPartial(paragraph);
}

void BasisUICoreTextParagraphDraw(
    BasisUICoreTextParagraph *paragraph,
    CGContextRef context,
    CGPoint origin,
    UIColor *textColor) {
    if (paragraph == NULL || paragraph->lines == NULL || context == NULL) {
        return;
    }
    CGContextSaveGState(context);
    CGContextSetTextMatrix(context, CGAffineTransformIdentity);
    CGContextSetFillColorWithColor(context, textColor.CGColor);

    CFIndex count = CFArrayGetCount(paragraph->lines);
    for (CFIndex i = 0; i < count; i++) {
        CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(paragraph->lines, i);
        CGFloat baselineY = origin.y + paragraph->lineBaselines[i];
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, origin.x, baselineY);
        CGContextScaleCTM(context, 1.0, -1.0);
        CGContextSetTextPosition(context, 0.0, 0.0);
        CTLineDraw(line, context);
        CGContextRestoreGState(context);
    }

    CGContextRestoreGState(context);
    paragraph->drawCount += 1;
}
