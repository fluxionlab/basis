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
}
