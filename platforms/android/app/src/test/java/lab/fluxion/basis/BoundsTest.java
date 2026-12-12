package lab.fluxion.basis;

import static org.junit.Assert.*;
import org.junit.Test;

public final class BoundsTest {
    @Test public void sharedEdge() {
        double[] boxes = {0, 0, 320, 480, 1, 2, 9, 10.25, 0, 10.25, 20, 20};
        assertArrayEquals(new int[]{0, 0, 640, 960, 2, 4, 18, 21, 0, 21, 40, 40},
                Bounds.pixels(14, boxes, 2));
    }

    @Test public void rejectEntireBatch() {
        double[] boxes = {0, 0, 320, 480, 1, 2, 9, 10, 0, 10, Double.NaN, 20};
        assertNull(Bounds.pixels(14, boxes, 2));
        assertNotNull(Bounds.pixels(6, boxes, 2));
        boxes[10] = Double.MAX_VALUE;
        assertNull(Bounds.pixels(14, boxes, 2));
        boxes[10] = 0;
        assertNull(Bounds.pixels(14, boxes, 2));
        assertNull(Bounds.pixels(16, boxes, 2));
        assertNull(Bounds.pixels(6, boxes, 0));
    }

    @Test public void editorBatch() {
        double[] data = new double[4 * Bounds.EDITOR_STRIDE];
        data[4] = 320;
        data[5] = 120;
        int a = Bounds.EDITOR_STRIDE, b = a * 3;
        data[a + 4] = data[b + 4] = 320;
        data[a + 5] = data[b + 3] = 48;
        data[b + 5] = 96;
        int[][] frames = Bounds.editor(data, 3, 2.51);
        assertArrayEquals(new int[]{0, 0, 803, 301}, frames[0]);
        assertArrayEquals(new int[]{0, 0, 803, 120}, frames[1]);
        assertNull(frames[2]);
        assertArrayEquals(new int[]{0, 120, 803, 241}, frames[3]);
        assertNull(Bounds.editor(data, 2, 2.51));
        assertNull(Bounds.editor(data, 3, Double.NaN));
        data[b + 5] = 48.01;
        assertEquals(121, Bounds.editor(data, 3, 2.51)[3][3]);
        data[b + 5] = 48.001;
        assertNull(Bounds.editor(data, 3, 2.51));
        data[b + 5] = Double.POSITIVE_INFINITY;
        assertNull(Bounds.editor(data, 3, 2.51));
    }
}
