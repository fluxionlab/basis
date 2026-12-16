package lab.fluxion.basis.ui;

import static org.junit.Assert.*;

import org.junit.Test;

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
}
