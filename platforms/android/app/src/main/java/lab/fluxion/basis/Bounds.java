package lab.fluxion.basis;

/** Convert shared physical edges as a unit before writing any LayoutParams. */
final class Bounds {
    static int[] pixels(int changed, double[] edges, double scale) {
        if ((changed & ~14) != 0 || edges.length != 12 || !(scale > 0 && scale <= 64)) return null;
        int[] out = new int[12];
        for (int slot = 1; slot <= 3; slot++) {
            if ((changed & (1 << slot)) == 0) continue;
            int start = (slot - 1) * 4;
            for (int i = start; i < start + 4; i++) {
                double edge = edges[i] * scale;
                if (!Double.isFinite(edge) || Math.abs(edge) > 0x7fffff) return null;
                out[i] = (int) Math.round(edge);
            }
            if (out[start + 2] <= out[start] || out[start + 3] <= out[start + 1]) return null;
        }
        return out;
    }
}
