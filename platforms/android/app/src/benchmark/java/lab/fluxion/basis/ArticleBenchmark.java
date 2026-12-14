package lab.fluxion.basis;

import android.app.Activity;
import android.content.res.Configuration;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Typeface;
import android.os.Vibrator;
import android.text.Editable;
import android.text.SpannableString;
import android.text.TextWatcher;
import android.text.style.AbsoluteSizeSpan;
import android.text.style.StyleSpan;
import android.util.Log;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;

/** ADB drives the ordinary host and an independent Views implementation. */
public final class ArticleBenchmark extends BenchmarkActivity {
    private TimedHost host;
    private ViewsArticle nativePage;
    private EditText field;
    private Button preview;
    private View openSheet;
    private long edited, drag, input, start, end;
    private double peak;
    private int stage;
    private boolean visible;

    private static final class TimedHost extends CounterActivity.Host {
        final ArrayList<int[]> batches = new ArrayList<>();
        int rows;
        long input, start, end;
        TimedHost(FrameLayout screen) { super(screen); }

        @Override boolean documentInput(int event) {
            if (event == DocumentToolbar.RELEASE) input = now();
            return super.documentInput(event);
        }
        @Override boolean flush() {
            boolean opening = input != 0 && start == 0;
            if (opening) start = now();
            if (!super.flush()) throw new IllegalStateException("Rejected article");
            if (opening) end = now();
            if (batches.isEmpty()) rows = stat(generation, 34);
            batches.add(new int[]{stat(generation, 8), stat(generation, 9), stat(generation, 10)});
            return true;
        }
    }

    private static final class Field extends EditText {
        int measures, layouts;
        Field(Activity context) { super(context); }
        @Override protected void onMeasure(int w, int h) {
            super.onMeasure(w, h);
            measures++;
        }
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            layouts++;
        }
    }

    private static final class Preview extends Button {
        int measures, layouts;
        Preview(Activity context) { super(context); }
        @Override protected void onMeasure(int w, int h) {
            super.onMeasure(w, h);
            measures++;
        }
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            layouts++;
        }
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private final class ViewsArticle {
        final TimedLabel title = new TimedLabel(ArticleBenchmark.this);
        final Preview open = new Preview(ArticleBenchmark.this);
        final ArrayList<Field> fields = new ArrayList<>();
        FrameLayout detail, sheet;
        TextView excerpt;
        int opens, attempts, closes, feedback;
        float origin;

        ViewsArticle() {
            LinearLayout page = new LinearLayout(ArticleBenchmark.this);
            page.setOrientation(LinearLayout.VERTICAL);
            page.setOnApplyWindowInsetsListener((view, insets) -> {
                Insets safe = insets.getInsets(WindowInsets.Type.systemBars() |
                        WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                view.setPadding(safe.left, safe.top, safe.right, safe.bottom);
                return insets;
            });
            LinearLayout bar = new LinearLayout(ArticleBenchmark.this);
            SpannableString text = new SpannableString("A中文🙂");
            text.setSpan(new AbsoluteSizeSpan(18, true), 1, 3, 0);
            text.setSpan(new StyleSpan(Typeface.BOLD), 1, 3, 0);
            title.setText(text);
            title.setTextSize(16);
            title.setGravity(Gravity.CENTER_VERTICAL);
            bar.addView(title, new LinearLayout.LayoutParams(0, dp(48), 1));
            open.setText("预览");
            open.setTextColor(Color.WHITE);
            open.setBackgroundColor(0xff144aa6);
            open.setOnClickListener(view -> showDetail());
            bar.addView(open, dp(64), dp(48));
            page.addView(bar);
            ScrollView scroll = new ScrollView(ArticleBenchmark.this);
            LinearLayout list = new LinearLayout(ArticleBenchmark.this);
            list.setOrientation(LinearLayout.VERTICAL);
            ImageView picture = new ImageView(ArticleBenchmark.this);
            try (InputStream image = getAssets().open("Article.png")) {
                Bitmap bitmap = BitmapFactory.decodeStream(image);
                if (bitmap.getWidth() != 288 || bitmap.getHeight() != 96) throw new IllegalStateException();
                picture.setImageBitmap(bitmap);
            } catch (IOException e) { throw new IllegalStateException(e); }
            list.addView(picture, dp(288), dp(96));
            for (int i = 1; i <= 32; i++) {
                Field editor = new Field(ArticleBenchmark.this);
                editor.setText("行" + i + "·5");
                editor.setTextSize(16);
                list.addView(editor, LinearLayout.LayoutParams.MATCH_PARENT, dp(48));
                fields.add(editor);
            }
            scroll.addView(list);
            page.addView(scroll);
            screen.addView(page);
            page.requestApplyInsets();
        }

        boolean hasHaptics() {
            Vibrator motor = getSystemService(Vibrator.class);
            return screen.isHapticFeedbackEnabled() && motor != null && motor.hasVibrator();
        }

        private void showDetail() {
            start = now();
            opens++;
            detail = new FrameLayout(ArticleBenchmark.this);
            sheet = new FrameLayout(ArticleBenchmark.this);
            sheet.setBackgroundColor(Color.WHITE);
            Insets safe = screen.getRootWindowInsets().getInsets(WindowInsets.Type.systemBars());
            sheet.setPadding(dp(16), safe.top, dp(16), 0);
            for (String name : new String[]{"返回列表", "文章信息"}) {
                Button button = new Button(ArticleBenchmark.this);
                button.setText(name);
                sheet.addView(button, new FrameLayout.LayoutParams(dp(96), dp(48),
                        Gravity.TOP | (name.equals("返回列表") ? Gravity.LEFT : Gravity.RIGHT)));
            }
            excerpt = new TextView(ArticleBenchmark.this);
            excerpt.setTextSize(24);
            for (Field editor : fields) if (editor.hasFocus()) excerpt.setText(editor.getText().toString());
            excerpt.setPadding(0, dp(64), 0, 0);
            sheet.addView(excerpt);
            detail.addView(sheet);
            detail.setOnTouchListener((view, event) -> {
                switch (event.getActionMasked()) {
                    case MotionEvent.ACTION_DOWN:
                        if (event.getX() >= dp(16)) return false;
                        attempts++;
                        origin = event.getX();
                        break;
                    case MotionEvent.ACTION_MOVE:
                        sheet.setTranslationX(Math.max(0, event.getX() - origin));
                        break;
                    case MotionEvent.ACTION_UP:
                        if (event.getX() - origin > view.getWidth() / 2f) {
                            screen.removeView(detail);
                            detail = null;
                            closes++;
                            if (hasHaptics()) {
                                feedback++;
                                screen.performHapticFeedback(HapticFeedbackConstants.CONFIRM);
                            }
                        } else sheet.setTranslationX(0);
                        break;
                    case MotionEvent.ACTION_CANCEL:
                        sheet.setTranslationX(0);
                }
                return true;
            });
            screen.addView(detail);
            end = now();
        }
    }

    @SuppressWarnings("deprecation")
    @Override void startScene() {
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING);
        stage = 0;
        input = start = end = edited = drag = 0;
        peak = 0;
        visible = false;
        if (basis) {
            host = new TimedHost(screen);
            host.observeInsets();
            host.start();
            preview = host.toolbar.preview;
        } else {
            nativePage = new ViewsArticle();
            preview = nativePage.open;
        }
    }

    private final TextWatcher watcher = new TextWatcher() {
        public void beforeTextChanged(CharSequence s, int begin, int count, int after) {}
        public void onTextChanged(CharSequence s, int begin, int before, int count) {}
        public void afterTextChanged(Editable value) { if (edited == 0) edited = now(); }
    };

    @Override public boolean dispatchTouchEvent(MotionEvent event) {
        if (stage == 2 && event.getActionMasked() == MotionEvent.ACTION_UP) input = now();
        if (stage >= 3 && event.getActionMasked() == MotionEvent.ACTION_DOWN) drag = now();
        return super.dispatchTouchEvent(event);
    }

    private void prompt(String action, View target) {
        int[] xy = new int[2];
        target.getLocationOnScreen(xy);
        Log.i(getIntent().getStringExtra("logTag"), action + " " + round + " " +
                (xy[0] + target.getWidth()/2) + " " + (xy[1] + target.getHeight()/2));
    }

    @Override public void doFrame(long time) {
        long sample = now();
        observe(time, (edited != 0 && stage == 1) || (input != 0 && stage == 2) || drag != 0);
        if (advance(sample)) release();
        else Choreographer.getInstance().postFrameCallback(this);
    }

    private boolean advance(long sample) {
        if (stage == 0) {
            if (!preview.isShown() || !hasWindowFocus()) return false;
            if (basis) {
                if (host.shownImage == null || !host.illustration.isLaidOut() || host.toolbar.title.draws == 0)
                    return false;
                for (int i = 0; i < host.editors.fields.size(); i++) {
                    EditorColumn.Field current = host.editors.fields.valueAt(i);
                    if (current.key == 3) field = current;
                }
            } else {
                if (nativePage.title.draws == 0) return false;
                field = nativePage.fields.get(2);
            }
            if (field == null || !field.isShown()) throw new IllegalStateException("Missing editor");
            beginRecord(sample, field.getText().toString());
            row.put("rows", basis ? host.rows : nativePage.fields.size());
            Configuration config = getResources().getConfiguration();
            row.put("font", config.fontScale);
            row.put("dark", (config.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES);
            field.addTextChangedListener(watcher);
            stage++;
            prompt("READY", field);
            return false;
        }
        if (stage == 1) {
            if (edited == 0 || !"行3·57".contentEquals(field.getText()) || (basis && host.pending)) return false;
            row.put("edited", field.getText().toString());
            row.put("edit_us", (sample-edited)/1000);
            stage++;
            prompt("OPEN", preview);
            return false;
        }
        View detail = basis ? host.detail : nativePage.detail;
        if (stage == 2) {
            if (detail == null || !detail.isLaidOut() || !detail.isShown()) return false;
            if (!visible) { visible = true; return false; }
            openSheet = basis ? host.detail.sheet : nativePage.sheet;
            row.put("excerpt", (basis ? host.detail.excerpt : nativePage.excerpt).getText().toString());
            if (basis) {
                input = host.input;
                start = host.start;
                end = host.end;
            }
            row.put("queue_us", (start-input)/1000);
            row.put("update_us", (end-start)/1000);
            row.put("paint_us", (sample-end)/1000);
            row.put("input_us", (sample-input)/1000);
            stage++;
            prompt("CANCEL", screen);
            return false;
        }
        if (stage == 3 && (detail == null || !detail.isShown() ||
                openSheet != (basis ? host.detail.sheet : nativePage.sheet)))
            throw new IllegalStateException("Detail lost before cancel completed (stage=3 drag=" +
                    drag + " peak=" + peak + ")");
        if (drag == 0) return false;
        peak = Math.max(peak, openSheet.getTranslationX() / screen.getWidth());
        if (stage == 3) {
            if (peak == 0 || openSheet.getTranslationX() != 0 || (basis && host.detail.transaction != 0))
                return false;
            row.put("cancel_us", (sample-drag)/1000);
            row.put("cancel_peak", peak);
            row.put("restored", (basis ? host.detail.excerpt : nativePage.excerpt).getText().toString());
            peak = drag = 0;
            stage++;
            prompt("COMMIT", screen);
            return false;
        }
        if (detail != null) return false;
        if (!field.hasFocus() || !field.isShown() || !preview.isShown()) throw new IllegalStateException("Lost focus");
        row.put("commit_us", (sample-drag)/1000);
        row.put("commit_peak", peak);
        row.put("end", field.getText().toString());
        if (field.hasSelection()) throw new IllegalStateException("Unexpected selection");
        row.put("caret", field.getSelectionStart());
        row.put("attempts", basis ? host.backDecisions : nativePage.attempts);
        row.put("opens", basis ? host.stat(host.generation, 48) : nativePage.opens);
        row.put("closes", basis ? host.stat(host.generation, 50) : nativePage.closes);
        row.put("capable", basis ? host.hasHaptics() : nativePage.hasHaptics());
        row.put("feedback", basis ? host.feedbackRequests : nativePage.feedback);
        row.put("frames", frames);
        if (basis) {
            row.put("draws", host.toolbar.title.draws);
            row.put("measures", host.toolbar.measures() + host.editors.measures);
            row.put("layouts", host.toolbar.layouts() + host.editors.layouts);
            row.put("paragraphs", host.measured);
            row.put("batches", host.batches);
            int[] stats = new int[55];
            for (int i = 0; i < stats.length; i++) stats[i] = host.stat(host.generation, i);
            row.put("stats", stats);
        } else {
            int measures = nativePage.title.measures + nativePage.open.measures;
            int layouts = nativePage.title.layouts + nativePage.open.layouts;
            for (Field editor : nativePage.fields) {
                measures += editor.measures;
                layouts += editor.layouts;
            }
            row.put("draws", nativePage.title.draws);
            row.put("measures", measures);
            row.put("layouts", layouts);
        }
        return true;
    }

    @Override void stopScene() {
        if (field != null) field.removeTextChangedListener(watcher);
        field = null;
        preview = null;
        openSheet = null;
        if (host != null) {
            host.stop();
            if (host.sessions() != 0 || host.pending || host.resources.size() != 0 || host.editors != null ||
                    host.column != null || host.toolbar != null || host.top() != null || host.shownImage != null ||
                    host.stagedImage != null) throw new IllegalStateException("Retained host");
            host = null;
        } else if (nativePage != null) {
            screen.removeAllViews();
            nativePage = null;
        }
    }
}
