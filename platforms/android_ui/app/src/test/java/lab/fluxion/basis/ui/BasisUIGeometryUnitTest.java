package lab.fluxion.basis.ui;

import static org.junit.Assert.*;

import org.junit.Test;

import java.util.Arrays;

public final class BasisUIGeometryUnitTest {
    @Test
    public void rgbaArgbRoundtripBijection() {
        int[] samples = {
            0x00000000,
            0xffffffff,
            0xdbeafeff,
            0x0f172aff,
            0x11223344,
            0x80ff00aa
        };
        for (int rgba : samples) {
            int argb = BasisUIGeometry.rgbaToArgb(rgba);
            assertEquals(rgba, BasisUIGeometry.argbToRgba(argb));
        }
        assertEquals(0xffdbeafe, BasisUIGeometry.rgbaToArgb(0xdbeafeff));
        assertEquals(0x44112233, BasisUIGeometry.rgbaToArgb(0x11223344));
    }

    @Test
    public void fixed2FormattingAndPixelSnapRoundtrip() {
        assertEquals("0.00", BasisUIGeometry.formatFixed2(0.0));
        assertEquals("0.00", BasisUIGeometry.formatFixed2(-0.0));
        assertEquals("0.00", BasisUIGeometry.formatFixed2(Double.NaN));
        assertEquals("2.50", BasisUIGeometry.formatFixed2(2.5));
        assertEquals("246.67", BasisUIGeometry.formatFixed2(740.0 / 3.0));
        assertEquals("-12.35", BasisUIGeometry.formatFixed2(-12.345));

        // 2x and 3x snapped grid roundtrip matches @layout pixel grid exactly.
        int px2 = BasisUIGeometry.snapPixels(22.5, 2.0);
        assertEquals(45, px2);
        assertEquals("22.50", BasisUIGeometry.formatFixed2(BasisUIGeometry.pixelToLogical(px2, 2.0)));

        int px3 = BasisUIGeometry.snapPixels(246.67, 3.0);
        assertEquals(740, px3);
        assertEquals("246.67", BasisUIGeometry.formatFixed2(BasisUIGeometry.pixelToLogical(px3, 3.0)));
    }

    @Test
    public void deterministicMeasureFormulaMatchesCrossHostSpec() {
        double[] single = BasisUIGeometry.deterministicMeasure(8, 18.0, false, 0.0);
        assertEquals(72.0, single[0], 0.001);
        assertEquals(22.5, single[1], 0.001);
        assertEquals(18.0, single[2], 0.001);
        assertEquals(18.0, single[3], 0.001);
        assertEquals(1.0, single[4], 0.001);

        double[] wrapped = BasisUIGeometry.deterministicMeasure(20, 16.0, true, 50.0);
        // rawW = 160.0 -> ceil(160 / 50) = 4 lines, height = 20 * 4 = 80
        assertEquals(50.0, wrapped[0], 0.001);
        assertEquals(80.0, wrapped[1], 0.001);
        assertEquals(16.0, wrapped[2], 0.001);
        assertEquals(76.0, wrapped[3], 0.001);
        assertEquals(4.0, wrapped[4], 0.001);
    }

    @Test
    public void littleEndianWireAndJsonEscaping() {
        byte[] buf = new byte[32];
        BasisUIGeometry.putU16LE(buf, 0, 0x1234);
        BasisUIGeometry.putI32LE(buf, 4, -42);
        BasisUIGeometry.putF64LE(buf, 8, 390.25);
        assertEquals(0x1234, BasisUIGeometry.readU16LE(buf, 0));
        assertEquals(-42, BasisUIGeometry.readI32LE(buf, 4));
        assertEquals(390.25, BasisUIGeometry.readF64LE(buf, 8), 0.0);
        assertEquals(8, BasisUIGeometry.align8(1));
        assertEquals(16, BasisUIGeometry.align8(16));

        StringBuilder sb = new StringBuilder();
        BasisUIGeometry.appendJsonString(sb, "a\"b\\c\n\t");
        assertEquals("\"a\\\"b\\\\c\\n\\t\"", sb.toString());
        assertEquals("Column", BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_COLUMN));
        assertEquals("Header", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_HEADER));
    }

    @Test
    public void listEditorWireKindsRolesAutofillAndSanitization() {
        assertEquals("ScrollView", BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_SCROLL_VIEW));
        assertEquals("TextField", BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_TEXT_FIELD));
        assertEquals(
                "MultilineTextField",
                BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD));
        assertEquals("TextField", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_TEXT_FIELD));
        assertEquals("ScrollArea", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_SCROLL_AREA));
        assertEquals("None", BasisUIGeometry.autofillKindName(BasisUIGeometry.AUTOFILL_NONE));
        assertEquals(
                "OneTimeCode",
                BasisUIGeometry.autofillKindName(BasisUIGeometry.AUTOFILL_ONE_TIME_CODE));
        assertEquals(1, BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS);
        assertEquals(2, BasisUIGeometry.BOX_STYLE_FLAG_CLIPS_TO_BOUNDS);
        assertEquals(4, BasisUIGeometry.BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS);
        assertEquals(8, BasisUIGeometry.BOX_STYLE_FLAG_DISABLED);
        assertEquals(16, BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN);
        assertEquals(32, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT);
        assertEquals(63, BasisUIGeometry.BOX_STYLE_FLAGS_VALID_MASK);
        assertEquals(15, BasisUIGeometry.VIEW_PRESSABLE);
        assertEquals("Pressable", BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_PRESSABLE));

        assertEquals(0.0, BasisUIGeometry.sanitizeNonNegDouble(-0.0), 0.0);
        assertEquals(0.0, BasisUIGeometry.sanitizeNonNegDouble(-12.5), 0.0);
        assertEquals(0.0, BasisUIGeometry.sanitizeNonNegDouble(Double.NaN), 0.0);
        assertEquals(0.0, BasisUIGeometry.sanitizeNonNegDouble(Double.POSITIVE_INFINITY), 0.0);
        assertEquals(1612.0, BasisUIGeometry.sanitizeNonNegDouble(1612.0), 0.0);

        assertEquals(0, BasisUIGeometry.clampInt(-5, 0, 10));
        assertEquals(10, BasisUIGeometry.clampInt(25, 0, 10));
        assertEquals(4, BasisUIGeometry.clampInt(4, 0, 10));

        // Scale=3.0 snapped scroll content height roundtrip matches Q-02 Step 16 ("129928.67").
        int px3 = BasisUIGeometry.snapPixels(129928.6666667, 3.0);
        assertEquals(389786, px3);
        assertEquals("129928.67", BasisUIGeometry.formatFixed2(BasisUIGeometry.pixelToLogical(px3, 3.0)));
    }

    @Test
    public void navCanvasKindsRolesHapticsAndColorClamping() {
        assertEquals(
                "NavigationStack",
                BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_NAVIGATION_STACK));
        assertEquals(
                "BottomSheet",
                BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_BOTTOM_SHEET));
        assertEquals(
                "CanvasView",
                BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_CANVAS_VIEW));
        assertEquals(14, BasisUIGeometry.VIEW_MODAL_DIALOG);
        assertEquals(
                "ModalDialog",
                BasisUIGeometry.viewKindName(BasisUIGeometry.VIEW_MODAL_DIALOG));
        assertEquals("Canvas", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_CANVAS));
        assertEquals("Adjustable", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_ADJUSTABLE));
        assertEquals("Sheet", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_SHEET));
        assertEquals(11, BasisUIGeometry.A11Y_DIALOG);
        assertEquals("Dialog", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_DIALOG));
        assertEquals(12, BasisUIGeometry.A11Y_ALERT);
        assertEquals("Alert", BasisUIGeometry.a11yRoleName(BasisUIGeometry.A11Y_ALERT));

        assertEquals("None", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_NONE));
        assertEquals("Light", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_LIGHT));
        assertEquals("Medium", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_MEDIUM));
        assertEquals("Heavy", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_HEAVY));
        assertEquals("Selection", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_SELECTION));
        assertEquals("Success", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_SUCCESS));
        assertEquals("Warning", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_WARNING));
        assertEquals("Error", BasisUIGeometry.hapticKindName(BasisUIGeometry.HAPTIC_ERROR));

        assertEquals(0.0, BasisUIGeometry.clampUnitProgress(-0.5), 0.0);
        assertEquals(0.0, BasisUIGeometry.clampUnitProgress(Double.NaN), 0.0);
        assertEquals(0.45, BasisUIGeometry.clampUnitProgress(0.45), 0.0);
        assertEquals(1.0, BasisUIGeometry.clampUnitProgress(2.5), 0.0);

        assertEquals(0, BasisUIGeometry.clampByte(-1.0));
        assertEquals(0, BasisUIGeometry.clampByte(Double.NaN));
        assertEquals(128, BasisUIGeometry.clampByte(0.5));
        assertEquals(255, BasisUIGeometry.clampByte(1.5));
        assertEquals(0xff2563eb, BasisUIGeometry.locusColorToArgb(37.0 / 255.0, 99.0 / 255.0, 235.0 / 255.0, 1.0));
        assertEquals(0x2563ebff, BasisUIGeometry.argbToRgba(BasisUIGeometry.locusColorToArgb(37.0 / 255.0, 99.0 / 255.0, 235.0 / 255.0, 1.0)));

        assertEquals(1.0, BasisUIGeometry.clampFontScale(0.0), 0.0);
        assertEquals(1.0, BasisUIGeometry.clampFontScale(Double.NaN), 0.0);
        assertEquals(1.5, BasisUIGeometry.clampFontScale(1.5), 0.0);
        assertEquals(8.0, BasisUIGeometry.clampFontScale(12.0), 0.0);
    }

    @Test
    public void mediaFormsConstantsAndImageUriValidation() {
        assertEquals(5, BasisUIGeometry.ROOT_MEDIA_FORMS);
        assertEquals(6, BasisUIGeometry.ROOT_MODAL_SHEET_INTERACTIVE);
        assertEquals(16, BasisUIGeometry.OP_REGISTER_IMAGE);
        assertEquals(17, BasisUIGeometry.OP_UNREGISTER_IMAGE);
        assertEquals(14, BasisUIGeometry.UPLINK_TEXT_INPUT_SUBMIT);
        assertEquals(28, BasisUIGeometry.STAT_ACTIVE_REGISTERED_IMAGES);
        assertEquals(16, BasisUIGeometry.TEXT_INPUT_FLAG_SECURE);
        assertEquals(32, BasisUIGeometry.TEXT_INPUT_FLAG_AUTOCORRECT);
        assertEquals(63, BasisUIGeometry.TEXT_INPUT_FLAGS_VALID_MASK);

        assertEquals("Username", BasisUIGeometry.autofillKindName(BasisUIGeometry.AUTOFILL_USERNAME));
        assertEquals("Password", BasisUIGeometry.autofillKindName(BasisUIGeometry.AUTOFILL_PASSWORD));
        assertEquals("Email", BasisUIGeometry.autofillKindName(BasisUIGeometry.AUTOFILL_EMAIL));

        assertTrue(BasisUIGeometry.isSafeRelativeAssetPath("Article.png"));
        assertTrue(BasisUIGeometry.isSafeRelativeAssetPath("icons/sub/logo.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath(null));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath(""));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("/Article.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("dir/"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("../Article.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("a/../b.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("a/./b.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("a//b.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("a\\b.png"));
        assertFalse(BasisUIGeometry.isSafeRelativeAssetPath("a\0b.png"));

        assertEquals(1, BasisUIGeometry.parseStrictMemoryImageId("1"));
        assertEquals(42, BasisUIGeometry.parseStrictMemoryImageId("42"));
        assertEquals(2147483647, BasisUIGeometry.parseStrictMemoryImageId("2147483647"));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId(null));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId(""));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId("0"));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId("01"));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId("-1"));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId("1a"));
        assertEquals(0, BasisUIGeometry.parseStrictMemoryImageId("2147483648"));

        assertEquals("/tmp/a.png", BasisUIGeometry.decodeSafeFileUriPath("file:///tmp/a.png"));
        assertEquals(
                "/tmp/my file.png",
                BasisUIGeometry.decodeSafeFileUriPath("file:///tmp/my%20file.png"));
        assertNull(BasisUIGeometry.decodeSafeFileUriPath("file:///tmp/bad%00.png"));
        assertNull(BasisUIGeometry.decodeSafeFileUriPath("file:///tmp/bad\0.png"));
        assertNull(BasisUIGeometry.decodeSafeFileUriPath("file:///tmp/bad%2"));
        assertNull(BasisUIGeometry.decodeSafeFileUriPath("file://relative.png"));
        assertNull(BasisUIGeometry.decodeSafeFileUriPath("https://example.invalid/a.png"));
    }

    @Test
    public void androidBackDispatchAndRegistrationCoversApi30Through35() {
        assertEquals(BasisUIGeometry.BACK_MODE_LEGACY, BasisUIGeometry.backDispatchModeForSdk(30));
        assertEquals(BasisUIGeometry.BACK_MODE_LEGACY, BasisUIGeometry.backDispatchModeForSdk(32));
        assertEquals(BasisUIGeometry.BACK_MODE_INVOKED_33, BasisUIGeometry.backDispatchModeForSdk(33));
        assertEquals(BasisUIGeometry.BACK_MODE_ANIMATION_34, BasisUIGeometry.backDispatchModeForSdk(34));
        assertEquals(BasisUIGeometry.BACK_MODE_ANIMATION_34, BasisUIGeometry.backDispatchModeForSdk(35));

        assertFalse(BasisUIGeometry.supportsOnBackInvokedCallback(30));
        assertFalse(BasisUIGeometry.supportsOnBackInvokedCallback(32));
        assertTrue(BasisUIGeometry.supportsOnBackInvokedCallback(33));
        assertTrue(BasisUIGeometry.supportsOnBackInvokedCallback(34));
        assertTrue(BasisUIGeometry.supportsOnBackInvokedCallback(35));

        // API 30-32: never registers OnBackInvokedCallback (uses onBackPressed fallback).
        assertEquals(
                BasisUIGeometry.BACK_REG_NOOP,
                BasisUIGeometry.computeBackRegistrationTransition(30, true, true, true, true, false));
        assertEquals(
                BasisUIGeometry.BACK_REG_NOOP,
                BasisUIGeometry.computeBackRegistrationTransition(32, true, true, true, true, false));

        // API 33 (Android 13): registers OnBackInvokedCallback when target exists, unregisters at root/unmount.
        assertEquals(
                BasisUIGeometry.BACK_REG_REGISTER,
                BasisUIGeometry.computeBackRegistrationTransition(33, true, true, true, true, false));
        assertEquals(
                BasisUIGeometry.BACK_REG_NOOP,
                BasisUIGeometry.computeBackRegistrationTransition(33, true, true, true, true, true));
        assertEquals(
                BasisUIGeometry.BACK_REG_UNREGISTER,
                BasisUIGeometry.computeBackRegistrationTransition(33, true, true, true, false, true));
        assertEquals(
                BasisUIGeometry.BACK_REG_UNREGISTER,
                BasisUIGeometry.computeBackRegistrationTransition(33, true, false, false, false, true));
        assertEquals(
                BasisUIGeometry.BACK_REG_NOOP,
                BasisUIGeometry.computeBackRegistrationTransition(33, false, true, true, true, false));

        // API 34-35: registers and unregisters OnBackAnimationCallback (subinterface of OnBackInvokedCallback).
        assertEquals(
                BasisUIGeometry.BACK_REG_REGISTER,
                BasisUIGeometry.computeBackRegistrationTransition(34, true, true, true, true, false));
        assertEquals(
                BasisUIGeometry.BACK_REG_UNREGISTER,
                BasisUIGeometry.computeBackRegistrationTransition(35, true, true, true, false, true));
    }

    @Test
    public void imageDecodeDimensionAndByteBudgetBounds() {
        assertEquals(16384, BasisUIGeometry.MAX_IMAGE_DIM);
        assertEquals(67108864L, BasisUIGeometry.MAX_IMAGE_DECODED_BYTES);

        assertTrue(BasisUIGeometry.isImageDimensionsWithinBudget(1, 1));
        assertTrue(BasisUIGeometry.isImageDimensionsWithinBudget(4096, 4096));
        assertTrue(BasisUIGeometry.isImageDimensionsWithinBudget(16384, 1024));
        assertTrue(BasisUIGeometry.isImageDimensionsWithinBudget(1024, 16384));

        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(0, 1));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(1, 0));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(-4, 4));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(4, -4));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(4097, 4096));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(5000, 5000));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(16385, 1));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(1, 16385));
        assertFalse(BasisUIGeometry.isImageDimensionsWithinBudget(16384, 16384));
    }

    private static byte[] buildBoxStyleRecord(
            int viewId,
            int bgRgba,
            int borderRgba,
            int a11yRole,
            double borderWidth,
            double cornerRadius,
            double opacity,
            int boxStyleFlags,
            String label,
            boolean writeExt,
            double hitSlopTop,
            double hitSlopLeft,
            double hitSlopBottom,
            double hitSlopRight,
            double pressedOpacity,
            String testId,
            int extReserved) {
        String safeLabel = (label != null) ? label : "";
        String safeTestId = (testId != null) ? testId : "";
        int labelUnits = safeLabel.length();
        int labelAligned = BasisUIGeometry.align8(labelUnits * 2);
        int extOff = 56 + labelAligned;
        int recLen = extOff;
        int testIdUnits = safeTestId.length();
        if (writeExt) {
            recLen = extOff + 48 + BasisUIGeometry.align8(testIdUnits * 2);
        }
        byte[] buf = new byte[recLen];
        Arrays.fill(buf, (byte) 0);
        BasisUIGeometry.putU16LE(buf, 0, BasisUIGeometry.OP_SET_BOX_STYLE);
        BasisUIGeometry.putU16LE(buf, 2, 0);
        BasisUIGeometry.putI32LE(buf, 4, recLen);
        BasisUIGeometry.putI32LE(buf, 8, viewId);
        BasisUIGeometry.putI32LE(buf, 12, bgRgba);
        BasisUIGeometry.putI32LE(buf, 16, borderRgba);
        BasisUIGeometry.putI32LE(buf, 20, a11yRole);
        BasisUIGeometry.putF64LE(buf, 24, borderWidth);
        BasisUIGeometry.putF64LE(buf, 32, cornerRadius);
        BasisUIGeometry.putF64LE(buf, 40, opacity);
        BasisUIGeometry.putI32LE(buf, 48, labelUnits);
        BasisUIGeometry.putI32LE(buf, 52, boxStyleFlags);
        for (int i = 0; i < labelUnits; i++) {
            BasisUIGeometry.putU16LE(buf, 56 + i * 2, safeLabel.charAt(i));
        }
        if (writeExt) {
            BasisUIGeometry.putF64LE(buf, extOff, hitSlopTop);
            BasisUIGeometry.putF64LE(buf, extOff + 8, hitSlopLeft);
            BasisUIGeometry.putF64LE(buf, extOff + 16, hitSlopBottom);
            BasisUIGeometry.putF64LE(buf, extOff + 24, hitSlopRight);
            BasisUIGeometry.putF64LE(buf, extOff + 32, pressedOpacity);
            BasisUIGeometry.putI32LE(buf, extOff + 40, testIdUnits);
            BasisUIGeometry.putI32LE(buf, extOff + 44, extReserved);
            for (int i = 0; i < testIdUnits; i++) {
                BasisUIGeometry.putU16LE(buf, extOff + 48 + i * 2, safeTestId.charAt(i));
            }
        }
        return buf;
    }

    @Test
    public void setBoxStyleExtensionDecodingAndValidation() {
        assertEquals(0.0, BasisUIGeometry.sanitizePressedOpacity(-0.5), 0.0);
        assertEquals(0.35, BasisUIGeometry.sanitizePressedOpacity(0.35), 0.0);
        assertEquals(1.0, BasisUIGeometry.sanitizePressedOpacity(1.5), 0.0);
        assertEquals(1.0, BasisUIGeometry.sanitizePressedOpacity(Double.NaN), 0.0);

        // 1. Backward-compatible HAS_EXT == 0 record with bits 0..4.
        int baseFlags =
                BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS
                        | BasisUIGeometry.BOX_STYLE_FLAG_CLIPS_TO_BOUNDS
                        | BasisUIGeometry.BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS
                        | BasisUIGeometry.BOX_STYLE_FLAG_DISABLED
                        | BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN;
        byte[] legacyRec =
                buildBoxStyleRecord(
                        7,
                        0x112233ff,
                        0x445566ff,
                        BasisUIGeometry.A11Y_BUTTON,
                        1.5,
                        8.0,
                        0.75,
                        baseFlags,
                        "Save",
                        false,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        1.0,
                        "",
                        0);
        BasisUIGeometry.DecodedBoxStyle legacy =
                BasisUIGeometry.decodeSetBoxStyle(legacyRec, 0, legacyRec.length);
        assertNotNull(legacy);
        assertEquals(7, legacy.viewId);
        assertEquals(0x112233ff, legacy.bgRgba);
        assertEquals(0x445566ff, legacy.borderRgba);
        assertEquals(BasisUIGeometry.A11Y_BUTTON, legacy.a11yRole);
        assertEquals(1.5, legacy.borderWidth, 0.0);
        assertEquals(8.0, legacy.cornerRadius, 0.0);
        assertEquals(0.75, legacy.opacity, 0.0);
        assertEquals(baseFlags, legacy.boxStyleFlags);
        assertEquals("Save", legacy.a11yLabel);
        assertEquals(0.0, legacy.hitSlopTop, 0.0);
        assertEquals(0.0, legacy.hitSlopLeft, 0.0);
        assertEquals(0.0, legacy.hitSlopBottom, 0.0);
        assertEquals(0.0, legacy.hitSlopRight, 0.0);
        assertEquals(1.0, legacy.pressedOpacity, 0.0);
        assertEquals("", legacy.testId);

        // 2. Full HAS_EXT == 1 record with asymmetric hit_slop, pressed_opacity, and UTF-16 test_id.
        int extFlags =
                BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS
                        | BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT;
        String surrogateTestId = "cta-\uD83D\uDE80-1";
        byte[] extRec =
                buildBoxStyleRecord(
                        9,
                        0x2563ebff,
                        0,
                        BasisUIGeometry.A11Y_BUTTON,
                        0.0,
                        4.0,
                        0.9,
                        extFlags,
                        "Accessible Label",
                        true,
                        4.0,
                        8.0,
                        12.0,
                        16.0,
                        0.45,
                        surrogateTestId,
                        0);
        BasisUIGeometry.DecodedBoxStyle decoded =
                BasisUIGeometry.decodeSetBoxStyle(extRec, 0, extRec.length);
        assertNotNull(decoded);
        assertEquals(9, decoded.viewId);
        assertEquals("Accessible Label", decoded.a11yLabel);
        assertEquals(4.0, decoded.hitSlopTop, 0.0);
        assertEquals(8.0, decoded.hitSlopLeft, 0.0);
        assertEquals(12.0, decoded.hitSlopBottom, 0.0);
        assertEquals(16.0, decoded.hitSlopRight, 0.0);
        assertEquals(0.45, decoded.pressedOpacity, 0.0);
        assertEquals(surrogateTestId, decoded.testId);

        // 3. Negative controls: unknown flag bit 64, non-zero ext_reserved, out-of-range values,
        //    truncation, non-zero padding, and invalid UTF-16 surrogates MUST all be rejected.
        byte[] badFlag =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, 64, "Bad", false, 0, 0, 0, 0, 1.0, "", 0);
        assertNull(BasisUIGeometry.decodeSetBoxStyle(badFlag, 0, badFlag.length));

        byte[] badReserved =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, 0, 0, 0, 0, 1.0, "tid", 1);
        assertNull(BasisUIGeometry.decodeSetBoxStyle(badReserved, 0, badReserved.length));

        byte[] badHitSlop =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, -1.0, 0, 0, 0, 1.0, "tid", 0);
        assertNull(BasisUIGeometry.decodeSetBoxStyle(badHitSlop, 0, badHitSlop.length));

        byte[] nanHitSlop =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, 0, Double.NaN, 0, 0, 1.0, "tid", 0);
        assertNull(BasisUIGeometry.decodeSetBoxStyle(nanHitSlop, 0, nanHitSlop.length));

        byte[] badPressedOpacityHigh =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, 0, 0, 0, 0, 1.25, "tid", 0);
        assertNull(
                BasisUIGeometry.decodeSetBoxStyle(
                        badPressedOpacityHigh, 0, badPressedOpacityHigh.length));

        byte[] badPressedOpacityNeg =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, 0, 0, 0, 0, -0.1, "tid", 0);
        assertNull(
                BasisUIGeometry.decodeSetBoxStyle(
                        badPressedOpacityNeg, 0, badPressedOpacityNeg.length));

        // HAS_EXT set but missing 48-byte extension payload (truncated).
        byte[] truncatedExt =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", false, 0, 0, 0, 0, 1.0, "", 0);
        assertNull(BasisUIGeometry.decodeSetBoxStyle(truncatedExt, 0, truncatedExt.length));

        // Non-zero padding byte after test_id (use a 3-unit test_id so 6B rounds up to 8B with 2B padding).
        byte[] paddedRec =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, 0, 0, 0, 0, 1.0, "tid", 0);
        assertNotNull(BasisUIGeometry.decodeSetBoxStyle(paddedRec, 0, paddedRec.length));
        byte[] badPad = Arrays.copyOf(paddedRec, paddedRec.length);
        badPad[badPad.length - 1] = 1;
        assertNull(BasisUIGeometry.decodeSetBoxStyle(badPad, 0, badPad.length));

        // Unpaired high surrogate in test_id.
        byte[] badSurrogate =
                buildBoxStyleRecord(
                        1, 0, 0, 0, 0.0, 0.0, 1.0, BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT,
                        "A", true, 0, 0, 0, 0, 1.0, "x\uD800", 0);
        assertNull(BasisUIGeometry.decodeSetBoxStyle(badSurrogate, 0, badSurrogate.length));
    }
}
