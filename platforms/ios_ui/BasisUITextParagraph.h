#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include <stdint.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct BasisUICoreTextParagraph {
    CFMutableArrayRef attrStrings;
    CFMutableArrayRef lines;
    CFMutableArrayRef lineStrings;
    CGFloat *lineBaselines;
    CGFloat *lineWidths;
    int32_t lineCount;
    double fontSize;
    int32_t fontWeight;
    int32_t textAlign;
    int32_t maxLines;
    BOOL ellipsis;
    BOOL truncated;
    double width;
    double height;
    double firstBaseline;
    double lastBaseline;
    int32_t drawCount;
} BasisUICoreTextParagraph;

/*
 * Shapes borrowed UTF-16 code units with CoreText (hard-newline segmentation +
 * grapheme-cluster-safe CTTypesetter wrapping + weight/align/maxLines/ellipsis)
 * and copies text immediately so the borrowed buffer is never retained.
 * Ownership transfers to `basis_text_pool_t`, which calls
 * `BasisUICoreTextParagraphDestroy` only when all four holder counts reach 0.
 */
BasisUICoreTextParagraph * _Nullable BasisUICoreTextParagraphCreateStyled(
    const uint16_t * _Nullable utf16,
    int32_t utf16Len,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth,
    int32_t fontWeight,
    int32_t textAlign,
    int32_t maxLines,
    BOOL ellipsis);

BasisUICoreTextParagraph * _Nullable BasisUICoreTextParagraphCreate(
    const uint16_t * _Nullable utf16,
    int32_t utf16Len,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth);

void BasisUICoreTextParagraphDestroy(BasisUICoreTextParagraph * _Nullable paragraph);

void BasisUICoreTextParagraphDrawInWidth(
    BasisUICoreTextParagraph *paragraph,
    CGContextRef context,
    CGPoint origin,
    CGFloat containerWidth,
    UIColor *textColor);

void BasisUICoreTextParagraphDraw(
    BasisUICoreTextParagraph *paragraph,
    CGContextRef context,
    CGPoint origin,
    UIColor *textColor);

NS_ASSUME_NONNULL_END
