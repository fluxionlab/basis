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

    @Test public void windowGeometry() {
        double[] batch = new double[3 * Bounds.EDITOR_STRIDE];
        batch[4] = batch[6] = 320;
        batch[5] = 120;
        batch[7] = 482500;
        batch[8] = 1;
        batch[9] = 482.5;
        int a = Bounds.EDITOR_STRIDE, b = a * 2;
        batch[a + 4] = 320;
        batch[b + 4] = 1.0/3;
        batch[a + 3] = 96.5;
        batch[a + 5] = batch[b + 3] = 144.5;
        batch[b + 5] = 144.5 + 1.0/3;
        int[][] frames = Bounds.editor(batch, 2, 3);
        assertEquals(1447500, Bounds.extent(batch[7], 3));
        assertEquals(1448, Bounds.extent(batch[9], 3));
        assertArrayEquals(new int[]{0, 290, 960, 434}, frames[1]);
        assertArrayEquals(new int[]{0, 434, 1, 435}, frames[2]);
        for (int slot : new int[]{6, 7, 9}) {
            double original = batch[slot];
            for (double invalid : new double[]{Double.NaN, -1, Double.POSITIVE_INFINITY, 3e6}) {
                batch[slot] = invalid;
                assertNull(Bounds.editor(batch, 2, 3));
            }
            batch[slot] = original;
        }
        batch[8] = 2;
        assertNull(Bounds.editor(batch, 2, 3));
    }
}
