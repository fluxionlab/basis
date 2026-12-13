package lab.fluxion.basis;

import android.app.Activity;
import android.os.CancellationSignal;
import androidx.credentials.CredentialManager;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.exceptions.GetCredentialException;
import java.util.function.Consumer;
import android.content.Context;
import android.content.res.Configuration;
import android.graphics.Canvas;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Handler;
import android.os.Looper;
import android.os.Message;
import android.widget.ImageView;
import java.util.Arrays;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Insets;
import android.os.Bundle;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.RelativeSizeSpan;
import android.text.style.StyleSpan;
import android.graphics.Typeface;
import android.text.TextPaint;
import android.util.SparseArray;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.IOException;
import java.lang.ref.WeakReference;
import java.util.IdentityHashMap;

public final class CounterActivity extends Activity {
    Host host;

    /** Select one logical editor after mount. Zero disables the hint. */
    public boolean setOneTimeCodeKey(int key) {
        if (Looper.myLooper() != Looper.getMainLooper() || host == null || host.editors == null || key < 0)
            return false;
        host.setOneTimeCodeKey(key);
        return true;
    }

    /** Use the associated domain and the package linked to the signing certificate. */
    public void signInWithPasskey(String domain, String application, Passkey.Service service,
                                  Consumer<Passkey.Result> completion) {
        Passkey.mainThread();
        if (host == null) completion.accept(Passkey.Result.UNAVAILABLE);
        else host.signInWithPasskey(domain, application, service, completion);
    }

    public void cancelPasskey() {
        Passkey.mainThread();
        if (host != null && host.login != null) host.login.cancel();
    }

    // API 30–34 need the same edge-to-edge coordinates enforced on API 35.
    @SuppressWarnings("deprecation")
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        if (BuildConfig.ROOT >= 3) {
            getWindow().setDecorFitsSystemWindows(false);
            getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING);
        }
        FrameLayout screen = new FrameLayout(this);
        screen.setBackgroundColor(Color.WHITE);
        setContentView(screen);
        host = (Host) getLastNonConfigurationInstance();
        WeakReference<CounterActivity> owner = new WeakReference<>(this);
        WeakReference<FrameLayout> target = new WeakReference<>(screen);
        screen.addOnLayoutChangeListener((view, left, top, right, bottom, l, t, r, b) -> {
            CounterActivity activity = owner.get();
            if (activity == null || activity.isDestroyed() || activity.isFinishing()
                    || right <= left || bottom <= top) return;
            Host current = activity.host;
            if (current == null || current.screen == null) {
                // Attach after layout returns. Adding children during layout can
                // defer their first requestLayout or trigger a second traversal.
                view.post(() -> {
                    CounterActivity a = owner.get();
                    FrameLayout frame = target.get();
                    if (a != null && frame != null) a.attachScreen(frame);
                });
            } else if (current.generation != 0 && (right - left != r - l || bottom - top != b - t)) {
                current.resize();
            }
        });
    }

    private void attachScreen(FrameLayout screen) {
        if (isDestroyed() || isFinishing()) return;
        if (host == null) {
            host = new Host(screen);
            if (BuildConfig.ROOT == 3 || BuildConfig.ROOT == 4) host.observeInsets();
            host.start();
        } else if (host.screen == null && host.generation != 0) {
            host.connect(screen);
        }
    }

    // Transfer to a fresh, unmeasured pool. The retained receiver contains
    // neither a View nor an Activity reference while configuration changes.
    @Override public Object onRetainNonConfigurationInstance() {
        if (host == null || host.generation == 0) return null;
        Host next = host.screen == null ? host : host.park();
        host = null;
        return next;
    }

    @SuppressWarnings("deprecation")
    @Override public void onBackPressed() {
        if (host != null && host.top() != null) host.top().systemClose();
        else super.onBackPressed();
    }

    @Override protected void onPause() {
        if (host != null && host.top() != null) host.top().interrupt();
        if (host != null) host.documentInput(DocumentToolbar.BACKGROUND);
        super.onPause();
    }

    @Override protected void onResume() {
        super.onResume();
        if (host != null) host.documentInput(DocumentToolbar.FOREGROUND);
    }

    @Override public void onConfigurationChanged(Configuration config) {
        super.onConfigurationChanged(config);
        if (host != null) host.appearance(config);
    }

    @Override protected void onDestroy() {
        if (host != null && host.generation != 0) host.stop();
        host = null;
        super.onDestroy();
    }

    static final class Label extends View {
        StaticLayout paragraph;
        int draws, measures, layouts;

        Label(Context context) { super(context); }

        @Override protected void onMeasure(int width, int height) {
            super.onMeasure(width, height);
            measures++;
        }

        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            layouts++;
        }

        @Override protected void onDraw(Canvas canvas) {
            if (paragraph == null) return;
            paragraph.draw(canvas);
            draws++;
        }
    }

    static class Host extends Native implements Choreographer.FrameCallback {
        FrameLayout screen;
        double scale;
        private WindowInsets insets;
        // The overlay spans the outer window. The bottom inset lifts the
        // drawer only for a docked keyboard, not for the navigation bar.
        Insets overlayInsets = Insets.NONE;
        // The tree, presentation and late readers have independent holds.
        final SparseArray<StaticLayout> resources = new SparseArray<>();
        final IdentityHashMap<StaticLayout, Integer> drawings = new IdentityHashMap<>();
        final SparseArray<StaticLayout> chartLines = new SparseArray<>();
        StaticLayout canvasCandidate;
        double[] canvasRecord;
        int freed, graphReads, graphDrops, captionTag;
        private boolean flushing;
        final SparseArray<StaticLayout> pool = new SparseArray<>();
        FrameLayout column;
        Chart.Page chartPage;
        Chart chart, board;
        android.widget.LinearLayout boardTools;
        EditorColumn editors;
        int oneTimeCodeKey;

        void setOneTimeCodeKey(int key) {
            if (key == oneTimeCodeKey) return;
            for (int i = 0; i < editors.fields.size(); i++) {
                EditorColumn.Field field = editors.fields.valueAt(i);
                if (field.key == key || field.key == oneTimeCodeKey) field.updateOneTimeCodeKey(key);
            }
            oneTimeCodeKey = key;
        }

        Passkey login;

        void signInWithPasskey(String domain, String application, Passkey.Service service,
                               Consumer<Passkey.Result> completion) {
            Passkey.mainThread();
            if (login != null || generation == 0 || editors == null || !screen.isAttachedToWindow()
                    || domain == null || domain.trim().isEmpty() || service == null
                    || !screen.getContext().getPackageName().equals(application)
                    || !service.available(domain, application)) {
                completion.accept(Passkey.Result.UNAVAILABLE);
                return;
            }
            login = new Passkey(this, domain, service, completion);
            login.start();
        }

        void showPasskey(GetCredentialRequest request, CancellationSignal signal,
                         CredentialManagerCallback<GetCredentialResponse, GetCredentialException> receiver) {
            Context context = screen.getContext();
            CredentialManager.create(context).getCredentialAsync(context, request, signal,
                    context.getMainExecutor(), receiver);
        }

        DocumentToolbar toolbar;
        ArticleDetail detail, drawer;
        ArticleDetail top() { return drawer != null ? drawer : detail; }
        int lastBack, backDecisions, feedbackRequests;
        ImageView illustration;
        Bitmap stagedImage, shownImage;
        int stagedToken, stagedTag, imageToken, backgroundDecodes, uiDeliveries;
        private int requestedTag;
        private boolean reportedNight;
        private int reportedFont;
        int titleAdoptions;
        Button button;
        Label label;
        StaticLayout title;
        int buttonTag;
        boolean pending, tinted;
        int generation, measured, retired, writes, inks, commits;

        Host(FrameLayout screen) {
            this.screen = screen;
            scale = screen.getResources().getDisplayMetrics().density;
        }

        boolean wantsChartCaption() { return true; }

        void start() {
            generation = open(screen.getWidth() / scale, screen.getHeight() / scale, scale);
            if (generation == 0) throw new IllegalStateException("Mount failed");
            if (BuildConfig.ROOT == 5 && wantsChartCaption() &&
                    chartInput(generation, Chart.CHART, 0, Chart.CAPTION, 0, 0) != 1) {
                stop();
                throw new IllegalStateException("Chart caption not available");
            }
            if (insets != null) resize();
            flush();
        }

        Host park() {
            Host next = new Host(screen);
            next.inherit(this);
            next.screen = null;
            return next;
        }

        void inherit(Host old) {
            if (old.editors != null && !old.editors.synchronize())
                throw new IllegalStateException("Pending editor input rejected");
            generation = replace(old, old.generation, screen.getWidth() / scale,
                    screen.getHeight() / scale, scale);
            if (generation == 0) throw new IllegalStateException("Replacement failed");
            oneTimeCodeKey = old.oneTimeCodeKey;
            old.detach();
        }

        void connect(FrameLayout screen) {
            this.screen = screen;
            scale = screen.getResources().getDisplayMetrics().density;
            if (BuildConfig.ROOT == 3 || BuildConfig.ROOT == 4) observeInsets();
            resize();
            flush();
        }

        void observeInsets() {
            insets = screen.getRootWindowInsets();
            WeakReference<Host> owner = new WeakReference<>(this);
            screen.setOnApplyWindowInsetsListener((view, next) -> {
                Host current = owner.get();
                if (current != null && current.screen == view && current.generation != 0) {
                    current.insets = next;
                    current.resize();
                }
                return next;
            });
            screen.requestApplyInsets();
        }

        void resize() {
            double width = screen.getWidth() / scale, height = screen.getHeight() / scale;
            Insets next = Insets.NONE;
            if (insets == null) {
                if (!viewport(generation, width, height, scale)) return;
            } else {
                Insets safe = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
                int ime = insets.getInsets(WindowInsets.Type.ime()).bottom;
                if (!editorViewport(generation, width, height, scale, safe.left / scale, safe.top / scale,
                        safe.right / scale, safe.bottom / scale, ime / scale)) return;
                next = Insets.of(safe.left, safe.top, safe.right, ime > safe.bottom ? ime : 0);
            }
            // A change to the window and insets can preserve every list
            // constraint. Update both retained layers even without a batch.
            overlayInsets = next;
            if (detail != null) detail.place(this);
            if (drawer != null) drawer.place(this);
            schedule();
        }

        private void attach(int tag, int flags) {
            if (column == null) {
                column = new FrameLayout(screen.getContext());
                screen.addView(column);
            }
            if ((flags & 1) != 0 && label == null) {
                label = new Label(screen.getContext());
                column.addView(label);
            }
            if (tag != 0 && button == null) {
                button = new Button(screen.getContext());
                button.setText("Increment");
                column.addView(button);
            }
            if (tag != 0 && buttonTag != tag) {
                final int source = generation;
                button.cancelPendingInputEvents();
                button.setPressed(false);
                WeakReference<Host> owner = new WeakReference<>(this);
                button.setOnClickListener(view -> {
                    Host current = owner.get();
                    if (current != null && view == current.button && view.isShown()
                            && current.buttonEvent(source, tag, 0, 1)) current.schedule();
                });
                button.setOnTouchListener((view, motion) -> {
                    Host current = owner.get();
                    if (current != null && motion.getActionMasked() == MotionEvent.ACTION_CANCEL
                            && view == current.button && view.isShown()
                            && current.buttonEvent(source, tag, 0, 2)) current.schedule();
                    return false;
                });
            }
            buttonTag = tag;
            if (tag != 0) {
                button.setVisibility((flags & 2) != 0 ? View.GONE : View.VISIBLE);
                if ((flags & 1) != 0) {
                    View last = (flags & 4) != 0 ? label : button;
                    if (column.getChildAt(1) != last) column.bringChildToFront(last);
                }
            }
        }

        private void removeButton() {
            if (button == null) return;
            button.setOnClickListener(null);
            button.setOnTouchListener(null);
            column.removeView(button);
            button = null;
            buttonTag = 0;
            title = null;
        }

        private void removeLabel() {
            if (label == null) return;
            label.paragraph = null;
            label.setContentDescription(null);
            ((FrameLayout)label.getParent()).removeView(label);
            label = null;
        }

        boolean event(int kind, String text) {
            if (!send(generation, kind, text)) return false;
            schedule();
            return true;
        }

        void schedule() {
            if (!pending && generation != 0) {
                pending = true;
                Choreographer.getInstance().postFrameCallback(this);
            }
        }

        @Override public void doFrame(long frameTimeNanos) {
            if (pending) flush();
        }

        boolean loadsSamplePicture() { return BuildConfig.ROOT == 4; }

        boolean flush() {
            if (flushing || generation == 0) return false;
            Choreographer.getInstance().removeFrameCallback(this);
            pending = false;
            flushing = true;
            boolean accepted;
            int before = commits;
            boolean hadChart = chart != null;
            try {
                accepted = (editors == null || editors.synchronize()) && tick(generation);
            } finally {
                flushing = false;
                collect();
            }
            if (accepted && chartPage != null && commits != before) {
                if (chart != null) chart.refreshElements();
                board.refreshElements();
                if (hadChart && chart == null) {
                    board.getParent().requestDisallowInterceptTouchEvent(stat(generation,19) > 0);
                    board.focusOperations();
                }
            }
            if (accepted && toolbar != null) {
                appearance(configuration());
                if (loadsSamplePicture() && title != null && shownImage == null && stagedImage == null
                        && editors.getChildAt(0) instanceof EditorColumn.Field first
                        && first.key == 1 && first.tag != requestedTag) {
                    // A new binding may retry a cancelled offscreen decode.
                    if (loadPicture(articleBytes(), first.tag)) requestedTag = first.tag;
                }
            }
            if (!accepted) schedule();
            return accepted;
        }

        void beginDraw(StaticLayout layout) {
            if (layout == null || (layout != title && (label == null || layout != label.paragraph)))
                throw new IllegalArgumentException("Not presented");
            drawings.put(layout, drawings.getOrDefault(layout, 0) + 1);
        }

        void endDraw(StaticLayout layout) {
            Integer count = drawings.get(layout);
            if (count == null) throw new IllegalArgumentException("Unknown drawing");
            if (count == 1) drawings.remove(layout);
            else drawings.put(layout, count - 1);
            collect();
        }

        private void collect() {
            if (flushing) return;
            for (int i = resources.size() - 1; i >= 0; i--) {
                StaticLayout layout = resources.valueAt(i);
                if (pool.get(resources.keyAt(i)) == null && chartLines.get(resources.keyAt(i)) == null
                        && layout != canvasCandidate && layout != title
                        && (label == null || layout != label.paragraph) && !drawings.containsKey(layout)) {
                    resources.removeAt(i);
                    freed++;
                }
            }
        }

        @Override double[] measure(String text, double size, double[] runs) {
            if (measured == Integer.MAX_VALUE) return null;
            int token = ++measured;
            StaticLayout paragraph = null;
            for (int i = 0; runs == null && i < resources.size(); i++) {
                StaticLayout held = resources.valueAt(i);
                if (pool.get(resources.keyAt(i)) == null && text.contentEquals(held.getText())
                        && held.getPaint().getTextSize() == (float) (size * scale)) {
                    paragraph = held;
                    token = resources.keyAt(i);
                    break;
                }
            }
            if (paragraph == null) {
                TextPaint paint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
                paint.setTextSize((float) (size * scale));
                CharSequence content = text;
                if (runs != null) {
                    paint.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
                    SpannableString styled = new SpannableString(text);
                    for (int i = 0; i < runs.length; i += 4) {
                        int start = (int) runs[i], end = (int) runs[i+1];
                        styled.setSpan(new RelativeSizeSpan((float) (runs[i+2] / 16)),
                                start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
                        styled.setSpan(new StyleSpan(runs[i+3] == 0 ? Typeface.NORMAL : Typeface.BOLD),
                                start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
                    }
                    content = styled;
                }
                int width = Math.max(1, (int) Math.ceil(Layout.getDesiredWidth(content, paint)));
                paragraph = StaticLayout.Builder.obtain(content, 0, content.length(), paint, width)
                        .setUseLineSpacingFromFallbacks(runs != null).setMaxLines(1).build();
                resources.put(token, paragraph);
            }
            pool.put(token, paragraph);
            return new double[]{token, paragraph.getWidth() / scale, paragraph.getHeight() / scale,
                    paragraph.getLineBaseline(0) / scale};
        }

        @Override void retire(int id) {
            if (pool.get(id) == null) throw new IllegalStateException("Unknown paragraph");
            // The label keeps its own reference until a replacement is confirmed.
            pool.remove(id);
            retired++;
        }

        void place(View view, int[] edges, int i) {
            int left = edges[i], top = edges[i + 1];
            int width = edges[i + 2] - left, height = edges[i + 3] - top;
            FrameLayout.LayoutParams previous = (FrameLayout.LayoutParams) view.getLayoutParams();
            if (previous.width != width || previous.height != height
                    || previous.leftMargin != left || previous.topMargin != top) {
                FrameLayout.LayoutParams next = new FrameLayout.LayoutParams(width, height, Gravity.TOP | Gravity.LEFT);
                next.leftMargin = left;
                next.topMargin = top;
                view.setLayoutParams(next);
                writes++;
            }
        }

        boolean stageParagraph(StaticLayout next) {
            label.paragraph = next;
            return true;
        }

        @Override boolean apply(int changed, int paragraph, int ink, double[] boxes, int tag, int flags) {
            StaticLayout next = pool.get(paragraph);
            int[] edges = Bounds.pixels(changed, boxes, scale);
            if (edges == null || ((changed & 4) != 0 && next == null)) return false;
            StaticLayout shared = null;
            if ((flags & 8) != 0) {
                shared = next != null ? next : label == null ? null : label.paragraph;
                if (shared == null) return false;
            }
            // A failed paragraph write must not publish any other mutation.
            boolean staged = next != null && label != null && (flags & 16) == 0;
            if (staged) {
                StaticLayout previous = label.paragraph;
                if (!stageParagraph(next)) {
                    label.paragraph = previous;
                    return false;
                }
            }
            if (column == null || (flags & 16) != 0) attach(tag, flags);
            if (title != shared) {
                title = shared;
                if (button != null) button.setText(title == null ? "Increment" : title.getText());
            }
            if ((changed & 2) != 0) place(column, edges, 0);
            if ((changed & 4) != 0) {
                place(label, edges, 4);
                if (!staged) label.paragraph = next;
                label.setContentDescription(next.getText());
            }
            if ((changed & 8) != 0) place(button, edges, 8);
            if (ink >= 0) {
                tinted = ink != 0;
                inks++;
            }
            if ((changed & 4) != 0 || ink >= 0) {
                label.paragraph.getPaint().setColor(tinted ? Color.BLUE : Color.BLACK);
                label.invalidate();
            }
            if (tag == 0) removeButton();
            if ((flags & 1) == 0) removeLabel();
            commits++;
            return true;
        }

        void didRoute(Chart target, int pointer, int kind) {}

        int canvasAction(int tag, int key, int kind, int x, int y) {
            int result = chartInput(generation,tag,key,kind,x,y);
            if (result >= 0) schedule();
            return result;
        }

        int boardAction(int kind) {
            if (board == null) return -1;
            int result = chartInput(generation, Chart.BOARD, 0, kind, 0, 0);
            if (result >= 0) {
                if (kind == Chart.LOST) board.image = null;
                schedule();
            }
            return result;
        }

        @Override void canvasHold(int change) {
            int id = Math.abs(change);
            StaticLayout line = resources.get(id);
            if (line == null || (change>0 ? pool.get(id)!=line || chartLines.get(id)!=null
                                          : chartLines.get(id)!=line))
                throw new IllegalStateException("Invalid chart hold");
            if (change>0) {
                chartLines.put(id,line);
                graphReads++;
            } else {
                chartLines.remove(id);
                graphDrops++;
            }
        }

        @Override final boolean applyCanvas(int tag, int count, double[] frame,
                    int boardTag, int boardCount, double[] sheet, double[] caption) {
            if (caption != null) {
                if (caption.length != 10) return false;
                StaticLayout line = chartLines.get((int)caption[1]);
                if (line == null || (caption[2]!=0 && pool.get((int)caption[2]) != line)
                        || (caption[7]!=0 && (frame == null || caption[7]!=caption[1]))) return false;
                canvasCandidate = line;
                canvasRecord = caption;
            }
            try {
                if (!applyCanvas(tag,count,frame,boardTag,boardCount,sheet)) return false;
                if (caption == null || caption[2] == 0) {
                    removeLabel();
                    captionTag = 0;
                } else {
                    if (label == null) {
                        label = new Label(screen.getContext());
                        ((FrameLayout)chartPage.getChildAt(0)).addView(label);
                    }
                    captionTag = (int)caption[0];
                    int[] edges = new int[4];
                    for (int i=0; i<4; ++i) edges[i] = Bounds.extent(caption[3+i],scale);
                    place(label,edges,0);
                    if (label.paragraph != canvasCandidate) {
                        label.paragraph = canvasCandidate;
                        label.setContentDescription(canvasCandidate.getText());
                        label.invalidate();
                    }
                }
                return true;
            } finally {
                canvasCandidate = null;
                canvasRecord = null;
            }
        }

        boolean applyCanvas(int tag, int count, double[] frame,
                                      int boardTag, int boardCount, double[] sheet) {
            boolean boardOnly = count == -1;
            if (tag != Chart.CHART || boardTag != Chart.BOARD ||
                    (frame == null) != (count <= 0) || count < -1 || (sheet == null) != (boardCount == 0)
                    || (frame == null && sheet == null && ((!boardOnly && canvasRecord == null) || chart == null))
                    || (chartPage == null && (sheet == null || (frame == null && !boardOnly)))
                    || (chartPage != null && chart == null && !boardOnly)) return false;
            Chart next = boardOnly ? null : chart == null ? new Chart(this, tag) : chart;
            Chart paper = board == null ? new Chart(this, boardTag) : board;
            if ((frame != null && !next.accepts(tag, count, frame))
                    || (sheet != null && !paper.accepts(boardTag, boardCount, sheet))) return false;
            if (frame != null) next.present(count, frame);
            if (sheet != null) paper.present(boardCount, sheet);
            if (chart != null && boardOnly) {
                chart.detach();
                chart = null;
            }
            if (chartPage == null) {
                chartPage = new Chart.Page(screen.getContext());
                chart = next;
                board = paper;
                boardTools = Chart.tools(this);
                FrameLayout content = (FrameLayout)chartPage.getChildAt(0);
                if (chart != null) content.addView(chart);
                content.addView(boardTools);
                content.addView(board);
                screen.addView(chartPage);
            }
            FrameLayout.LayoutParams r = (FrameLayout.LayoutParams)board.getLayoutParams();
            FrameLayout.LayoutParams old = (FrameLayout.LayoutParams)boardTools.getLayoutParams();
            int t = r.topMargin - Bounds.extent(68, scale), h = Bounds.extent(48, scale);
            if (old.width != r.width || old.height != h || old.leftMargin != r.leftMargin || old.topMargin != t) {
                FrameLayout.LayoutParams tools = new FrameLayout.LayoutParams(r.width, h);
                tools.leftMargin = r.leftMargin;
                tools.topMargin = t;
                boardTools.setLayoutParams(tools);
            }
            View content = chartPage.getChildAt(0);
            if (frame != null || sheet != null) {
                int height = Bounds.extent((frame == null ? sheet : frame)[1], scale);
                if (content.getMinimumHeight() != height) content.setMinimumHeight(height);
            }
            commits++;
            return true;
        }

        boolean moveEditor(EditorColumn.Field field, int position) {
            if (editors == null || !editors.synchronize()
                    || !move(field.generation, field.tag, position)) return false;
            schedule();
            return true;
        }

        boolean documentInput(int event) {
            if (toolbar == null || !documentEvent(generation, event)) return false;
            schedule();
            return true;
        }

        Configuration configuration() { return screen.getResources().getConfiguration(); }

        void appearance(Configuration config) {
            int nextFont = Math.round(config.fontScale * 1000);
            if (toolbar != null && title != null && reportedFont != nextFont && fontScale(generation, nextFont)) {
                reportedFont = nextFont;
                schedule();
            }
            boolean dark = (config.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
            if (reportedNight != dark && documentInput(dark ? DocumentToolbar.DARK : DocumentToolbar.LIGHT))
                reportedNight = dark;
        }

        // The worker owns only a private copy of the bytes and primitive
        // identity. Resolve its weak receiver on the main looper, where JNI
        // checks the exact peer, generation, row tag and current request.
        static final class Decode extends Thread {
            final WeakReference<Host> owner;
            final int generation, tag, request;
            private byte[] bytes;
            Bitmap pixels;
            boolean background;

            Decode(Host host, int tag, int request, byte[] data) {
                owner = new WeakReference<>(host);
                generation = host.generation;
                this.tag = tag;
                this.request = request;
                bytes = data.clone();
            }

            @Override public void run() {
                background = Looper.myLooper() != Looper.getMainLooper();
                pixels = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
                bytes = null;
                if (pixels != null && (pixels.getWidth() > 16384 || pixels.getHeight() > 16384))
                    pixels = null;
                new Delivery().obtainMessage(0, this).sendToTarget();
            }
        }

        private static final class Delivery extends Handler {
            Delivery() { super(Looper.getMainLooper()); }
            @Override public void handleMessage(Message message) {
                Decode job = (Decode) message.obj;
                Host host = job.owner.get();
                if (host != null) host.deliverPicture(job);
            }
        }

        private void discardCandidate() {
            stagedImage = null;
            stagedToken = stagedTag = 0;
        }

        private byte[] articleBytes() {
            try (InputStream asset = screen.getContext().getAssets().open("Article.png")) {
                ByteArrayOutputStream bytes = new ByteArrayOutputStream();
                byte[] buffer = new byte[4096];
                int n;
                while ((n = asset.read(buffer)) != -1) bytes.write(buffer, 0, n);
                return bytes.toByteArray();
            } catch (IOException error) {
                return new byte[0]; // A failed load keeps the normal placeholder.
            }
        }

        boolean loadPicture(byte[] data, int request) {
            if (Looper.myLooper() != Looper.getMainLooper() || flushing || editors == null || data == null)
                return false;
            for (int i = 0; i < editors.fields.size(); i++) {
                EditorColumn.Field field = editors.fields.valueAt(i);
                if (field.key != 1) continue;
                if (!picture(generation, field.tag, request, false, 0, 0)) return false;
                discardCandidate();
                new Decode(this, field.tag, request, data).start();
                schedule();
                return true;
            }
            return false;
        }

        void deliverPicture(Decode job) {
            if (Looper.myLooper() != Looper.getMainLooper() || job.owner.get() != this)
                return;
            // The Thread object can outlive delivery. Transfer or drop its
            // pixel reference even on cancellation or a detached receiver.
            Bitmap bitmap = job.pixels;
            job.pixels = null;
            if (generation == 0) return;
            if (!picture(job.generation, job.tag, job.request, true, bitmap == null ? 0 : bitmap.getWidth(),
                    bitmap == null ? 0 : bitmap.getHeight())) return;
            if (job.background) backgroundDecodes++;
            uiDeliveries++;
            stagedImage = bitmap;
            stagedToken = bitmap == null ? 0 : job.request;
            stagedTag = bitmap == null ? 0 : job.tag;
            schedule();
        }

        private void installPicture(int token, Bitmap pixels, int[] edges) {
            shownImage = pixels;
            imageToken = token;
            discardCandidate();
            if (edges == null) {
                if (illustration != null) {
                    illustration.setImageDrawable(null);
                    editors.removeView(illustration);
                    illustration = null;
                }
                return;
            }
            if (illustration == null) {
                illustration = new ImageView(screen.getContext());
                illustration.setScaleType(ImageView.ScaleType.FIT_XY);
                illustration.setId(View.generateViewId());
                illustration.setContentDescription("插图");
                illustration.setBackgroundColor(Color.GRAY);
                editors.addView(illustration);
            }
            place(illustration, edges, 0);
            illustration.setImageBitmap(pixels);
        }

        boolean hasHaptics() {
            android.os.Vibrator motor = screen.getContext().getSystemService(android.os.Vibrator.class);
            return screen.isHapticFeedbackEnabled() && motor != null && motor.hasVibrator();
        }

        void playFeedback() {
            screen.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM);
        }

        @Override void feedback() {
            if (hasHaptics()) {
                feedbackRequests++;
                playFeedback();
            }
        }

        private void removeDetail() {
            if (detail == null) return;
            if (drawer != null) {
                drawer.detach(this);
                drawer = null;
            }
            detail.detach(this);
            detail = null;
        }

        private void applyNavigation(int page, int drawerId, int transaction, double progress, String excerpt) {
            if (page < 0) return;
            if (page == 0) {
                removeDetail();
                announceNavigation(toolbar.preview);
                return;
            }
            Button focus = null;
            if (detail == null) {
                detail = new ArticleDetail(this, page, excerpt, false);
                detail.place(this);
                focus = detail.back;
            }
            if (drawerId != 0 && drawer == null) {
                detail.cover(true);
                drawer = new ArticleDetail(this, drawerId, detail.excerpt.getText().toString(), true);
                drawer.place(this);
                focus = drawer.back;
            } else if (drawerId == 0 && drawer != null) {
                drawer.detach(this);
                drawer = null;
                detail.cover(false);
                focus = detail.openDrawer;
            }
            top().present(transaction, progress);
            if (focus != null) announceNavigation(focus);
        }

        void announceNavigation(Button target) {
            // Accessibility focus is separate from the live EditText and IME.
            target.performAccessibilityAction(
                    android.view.accessibility.AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null);
        }

        @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
                int permille, int mask, int page, int drawerId, int transaction, double progress, String excerpt) {
            if (!screen.isAttachedToWindow()) return false;
            if (mask == (1 << 7)) { // EDITOR_NAVIGATION alone
                applyNavigation(page, drawerId, transaction, progress, excerpt);
                commits++;
                return true;
            }
            StaticLayout next = pool.get(paragraph);
            if (paragraph != 0 && (next == null ||
                    next.getPaint().getTextSize() != (float) (16.0 * permille / 1000 * scale))) return false;
            int length = (values.length + 1) * EditorColumn.STRIDE;
            int token = 0;
            Bitmap pixels = null;
            int[] pictureEdges = null;
            boolean pictureChanged = changes.length == length + EditorColumn.STRIDE;
            if (pictureChanged) {
                token = (int) changes[length + 1];
                if (token != 0) {
                    pixels = token == imageToken ? shownImage : token == stagedToken ? stagedImage : null;
                    if (pixels == null) return false;
                }
                if (changes[length] != 0) {
                    pictureEdges = Bounds.pixels(2, Arrays.copyOfRange(changes, length + 2, changes.length), scale);
                    if (pictureEdges == null) return false;
                }
                changes = Arrays.copyOf(changes, length);
            }
            FrameLayout.LayoutParams[] frames = EditorColumn.frames(changes, values.length, scale);
            if (frames == null) return false;
            int flags = (int) changes[0];
            int[] edges = null;
            if (flags > 0) {
                edges = Bounds.pixels(6, new double[]{changes[1], changes[10], changes[11], changes[13],
                        changes[11], changes[10], changes[12], changes[13], 0, 0, 0, 0}, scale);
                if (edges == null) return false;
            }
            boolean first = editors == null;
            if (first) {
                editors = new EditorColumn(this);
                column = changes[8] == 1 ? new EditorViewport(editors) : editors;
                screen.addView(column);
            }
            if (!editors.apply(first, reordered, changes, values, frames)) {
                // A published column can refuse only before mutating it.
                if (!first) return false;
                editors.detach();
                screen.removeView(column);
                column = editors = null;
                return false;
            }
            if (pictureChanged) installPicture(token, pixels, pictureEdges);
            // Keep fields at indexes 0..count-1, including after a reorder.
            if (reordered && illustration != null) editors.bringChildToFront(illustration);
            if (flags < 0) {
                title = null;
                toolbar.detach(this);
                toolbar = null;
            } else {
                if (flags > 0 && toolbar == null) {
                    toolbar = new DocumentToolbar(this, next != null);
                    reportedFont = permille;
                    reportedNight = (flags & 8) != 0;
                }
                if (toolbar != null) {
                    boolean adopted = next != null && next != title;
                    if (adopted) {
                        title = next;
                        titleAdoptions++;
                        toolbar.title.paragraph = next;
                        toolbar.title.setContentDescription(next.getText().toString());
                        toolbar.title.invalidate();
                    }
                    toolbar.apply(this, flags > 0 ? flags : toolbar.flags(), edges, reordered, adopted);
                }
            }
            applyNavigation(page, drawerId, transaction, progress, excerpt);
            // Before the first picture frame the slot can be removed
            // without an image record. Its confirmed owner is authoritative.
            if (stagedImage != null && (toolbar == null || editors.fields.get(stagedTag) == null))
                discardCandidate();
            commits++;
            return true;
        }

        void stop() {
            if (!close(generation)) throw new IllegalStateException("Unbalanced native teardown");
            detach();
        }

        private void detach() {
            Choreographer.getInstance().removeFrameCallback(this);
            pending = false;
            if (screen != null) screen.setOnApplyWindowInsetsListener(null);
            insets = null;
            generation = 0;
            if (login != null) login.cancel();
            removeButton();
            removeLabel();
            title = null;
            installPicture(0, null, null);
            removeDetail();
            if (toolbar != null) toolbar.detach(this);
            toolbar = null;
            if (chartPage != null) {
                chartPage.requestDisallowInterceptTouchEvent(false);
                Chart.detachTools(boardTools);
                boardTools = null;
                board.detach();
                board = null;
                if (chart != null) chart.detach();
                screen.removeView(chartPage);
                chart = null;
                chartPage = null;
            }
            if (editors != null) editors.detach();
            editors = null;
            if (column != null) screen.removeView(column);
            column = null;
            collect();
            if (measured != retired || pool.size() != 0 || graphReads != graphDrops || chartLines.size() != 0
                    || canvasCandidate != null || canvasRecord != null || resources.size() != drawings.size())
                throw new IllegalStateException("Unbalanced teardown");
        }
    }
}
