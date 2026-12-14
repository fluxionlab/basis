package lab.fluxion.basis;

/** Convert shared physical edges as a unit before writing any LayoutParams. */
final class Bounds {
    private static boolean box(double[] edges, int offset, double scale, int[] out, int start) {
        for (int i = 0; i < 4; i++) {
            double edge = edges[offset + i] * scale;
            if (!Double.isFinite(edge) || Math.abs(edge) > 0x7fffff) return false;
            out[start + i] = (int) Math.round(edge);
        }
        return out[start + 2] > out[start] && out[start + 3] > out[start + 1];
    }

    static final int EDITOR_STRIDE = 14;

    static int extent(double points, double scale) {
        double pixels = points * scale;
        return pixels >= 0 && pixels <= 0x7fffff ? (int) Math.round(pixels) : -1;
    }

    static int[][] editor(double[] batch, int count, double scale) {
        if (count < 0 || count > 64 || batch.length != (count + 1) * EDITOR_STRIDE
                || !(scale > 0 && scale <= 64)) return null;
        int[][] frames = new int[count + 1][];
        for (int i = 0; i <= count; i++) {
            int p = i * EDITOR_STRIDE + 2;
            if (batch[p] == 0 && batch[p + 1] == 0 && batch[p + 2] == 0 && batch[p + 3] == 0)
                continue;
            frames[i] = new int[4];
            if (!box(batch, p, scale, frames[i], 0)) return null;
        }
        if ((frames[0] != null && (extent(batch[6], scale) < 0 || extent(batch[7], scale) < 0))
                || !(batch[8] == 0 || (batch[8] == 1 && extent(batch[9], scale) >= 0))) return null;
        return frames;
    }

    static int[] pixels(int changed, double[] edges, double scale) {
        if ((changed & ~14) != 0 || edges.length != 12 || !(scale > 0 && scale <= 64)) return null;
        int[] out = new int[12];
        for (int slot = 1; slot <= 3; slot++) {
            if ((changed & (1 << slot)) == 0) continue;
            int start = (slot - 1) * 4;
            if (!box(edges, start, scale, out, start)) return null;
        }
        return out;
    }
}
