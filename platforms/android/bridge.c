#include "basis.h"
#ifndef BASIS_CANVAS
#define BASIS_CANVAS 0
#endif
#ifndef BASIS_EDITOR
#define BASIS_EDITOR 0
#endif
#if BASIS_EDITOR_REPLAY
#include "editor_replay.h"
#endif
#include <jni.h>
#include <stdlib.h>
#include "lab_fluxion_basis_Native.h"

_Static_assert(sizeof(jint) == 4 && sizeof(jchar) == 2 && sizeof(jdouble) == 8, "JNI ABI");

typedef struct {
    JNIEnv *env;
    jobject peer;
    jmethodID measure, retire, apply, editors, feedback, canvas, hold;
    const EditorBatch *submitting;
} Scope;

// Only borrow the receiver and environment across a synchronous callback.
// The weak reference verifies that a token belongs to this exact receiver.
typedef struct Session {
    BasisHost host;
    Scope scope;
    jweak owner;
    struct Session *next;
} Session;

static Session *sessions;

static Session *find(JNIEnv *env, jobject peer, jint generation) {
    for (Session *s = sessions; s; s = s->next) {
        if (s->host.generation == (uint32_t)generation &&
            (*env)->IsSameObject(env, peer, s->owner)) return s;
    }
    return NULL;
}

static BasisShape measure_runs(void *context, const uint16_t *chars, int32_t length, double size,
                               const BasisRun *runs, int32_t count) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if ((*env)->ExceptionCheck(env)) return (BasisShape){0};
    jstring text = (*env)->NewString(env, chars, length);
    if (!text) return (BasisShape){0};
    jdoubleArray styles = NULL;
    if (count) {
        jdouble fields[4 * 32];
        for (int32_t i = 0; i < count; ++i) {
            fields[i*4] = runs[i].start;
            fields[i*4+1] = runs[i].end;
            fields[i*4+2] = runs[i].size;
            fields[i*4+3] = runs[i].bold;
        }
        styles = (*env)->NewDoubleArray(env, count * 4);
        if (styles) (*env)->SetDoubleArrayRegion(env, styles, 0, count * 4, fields);
        if (!styles || (*env)->ExceptionCheck(env)) {
            if (styles) (*env)->DeleteLocalRef(env, styles);
            (*env)->DeleteLocalRef(env, text);
            return (BasisShape){0};
        }
    }
    jdoubleArray result = (*env)->CallObjectMethod(env, s->peer, s->measure, text, size, styles);
    if (styles) (*env)->DeleteLocalRef(env, styles);
    (*env)->DeleteLocalRef(env, text);
    if ((*env)->ExceptionCheck(env) || !result) return (BasisShape){0};
    jdouble values[4] = {0};
    if ((*env)->GetArrayLength(env, result) == 4)
        (*env)->GetDoubleArrayRegion(env, result, 0, 4, values);
    (*env)->DeleteLocalRef(env, result);
    if (!(values[0] >= 1 && values[0] <= INT32_MAX) || values[0] != (int32_t)values[0])
        return (BasisShape){0};
    return (BasisShape){(int32_t)values[0], values[1], values[2], values[3]};
}

static BasisShape measure(void *context, const uint16_t *chars, int32_t length, double size) {
    return measure_runs(context, chars, length, size, NULL, 0);
}

static void retire(void *context, int32_t id) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if (!(*env)->ExceptionCheck(env)) (*env)->CallVoidMethod(env, s->peer, s->retire, id);
}

static void canvas_hold(void *context, int32_t change) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if (!(*env)->ExceptionCheck(env)) (*env)->CallVoidMethod(env, s->peer, s->hold, change);
}

static void feedback(void *context) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if (!(*env)->ExceptionCheck(env)) (*env)->CallVoidMethod(env, s->peer, s->feedback);
}

// Seven page and frame scalars, then damage rectangles (xywh), followed
// by fills in paint order (xywh and unsigned RGBA). All values are copied.
static jdoubleArray canvas_frame(void *context, const CanvasSurface *b) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if ((*env)->ExceptionCheck(env)) return 0;
    jdouble data[7 + CANVAS_MAX_DAMAGE*4 + CANVAS_MAX_OPS*5] = {
        b->content_width, b->content_height, b->scale, b->frame.x, b->frame.y,
        b->frame.x + b->frame.width, b->frame.y + b->frame.height
    };
    int n = 7;
    for (int i = 0; i < b->damage_count + b->fill_count; ++i) {
        int j = i - b->damage_count;
        CanvasRect r = j < 0 ? b->damage[i] : b->fills[j].rect;
        data[n++] = r.x;
        data[n++] = r.y;
        data[n++] = r.width;
        data[n++] = r.height;
        if (j >= 0) data[n++] = b->fills[j].rgba;
    }
    jdoubleArray frame = (*env)->NewDoubleArray(env, n);
    if (!frame) return 0;
    (*env)->SetDoubleArrayRegion(env, frame, 0, n, data);
    return frame;
}

static int apply_canvas(void *context, const CanvasBatch *b) {
    Scope *s = context;
    JNIEnv *env = s->env;
    // Fixed slots allow a board-only or a chart-only update without an
    // empty display list ever reaching the sibling's presentation code.
    jdoubleArray frames[2] = {NULL, NULL}, caption = NULL;
    jint counts[2] = {b->board_only ? -1 : 0, 0};
    jboolean ok = 0;
    for (int i = 0; i < b->count; ++i) {
        int slot = b->items[i].tag-CANVAS_CHART;
        counts[slot] = b->items[i].damage_count;
        frames[slot] = canvas_frame(context, &b->items[i]);
        if (!frames[slot] || (*env)->ExceptionCheck(env)) goto cleanup;
    }
    if (b->caption.tag) {
        CanvasRect box = b->caption.frame;
        const CanvasSurface *chart = b->count && b->items[0].tag == CANVAS_CHART ? &b->items[0] : NULL;
        jdouble fields[] = {b->caption.tag, b->caption.paragraph, b->caption.label,
            box.x, box.y, box.x+box.width, box.y+box.height,
            chart ? chart->paragraph : 0, chart ? chart->ink.x : 0, chart ? chart->ink.y : 0};
        caption = (*env)->NewDoubleArray(env, 10);
        if (!caption) goto cleanup;
        (*env)->SetDoubleArrayRegion(env, caption, 0, 10, fields);
        if ((*env)->ExceptionCheck(env)) goto cleanup;
    }
    ok = (*env)->CallBooleanMethod(env, s->peer, s->canvas,
            CANVAS_CHART, counts[0], frames[0], CANVAS_BOARD, counts[1], frames[1], caption);
cleanup:
    if (caption) (*env)->DeleteLocalRef(env, caption);
    for (int i = 0; i < 2; ++i)
        if (frames[i]) (*env)->DeleteLocalRef(env, frames[i]);
    return !(*env)->ExceptionCheck(env) && ok;
}

static int apply(void *context, const BasisBatch *batch) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if ((*env)->ExceptionCheck(env)) return 0;
    jdoubleArray boxes = (*env)->NewDoubleArray(env, 12);
    if (!boxes) return 0;
    jdouble data[12] = {0};
    for (int slot = BASIS_COLUMN; slot <= BASIS_BUTTON; slot++) {
        if (!(batch->changed & (1u << slot))) continue;
        BasisView v = batch->views[slot];
        int index = (slot - 1) * 4;
        data[index] = v.x;
        data[index + 1] = v.y;
        data[index + 2] = v.x + v.width;
        data[index + 3] = v.y + v.height;
    }
    (*env)->SetDoubleArrayRegion(env, boxes, 0, 12, data);
    jboolean ok = 0;
    if (!(*env)->ExceptionCheck(env)) {
        int ink = batch->ink_changed ? batch->tinted : -1;
        jint flags = batch->label | batch->hidden << 1 | batch->reverse << 2 | batch->shared << 3
            | batch->structure << 4;
        ok = (*env)->CallBooleanMethod(env, s->peer, s->apply, (jint)batch->changed,
                                       batch->views[BASIS_LABEL].paragraph, ink, boxes,
                                       (jint)batch->button_tag, flags);
    }
    (*env)->DeleteLocalRef(env, boxes);
    return !(*env)->ExceptionCheck(env) && ok;
}

// One synchronous call per batch. Row zero is the column. Each following
// record has a key, tag, four edges, content size and six edit fields.
// A zero right-left extent means no box, a null String means no value.
enum { STRIDE = 14 };
static int apply_editors(void *context, const EditorBatch *batch) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if ((*env)->ExceptionCheck(env)) return 0;
    jclass string = (*env)->FindClass(env, "java/lang/String");
    if (!string) return 0;
    // A pure navigation transform needs no per-editor records.
    int n = batch->command_mask == (1u << EDITOR_NAVIGATION) ? 0 : batch->order.count;
    jobjectArray values = (*env)->NewObjectArray(env, n, string, NULL);
    (*env)->DeleteLocalRef(env, string);
    if (!values) return 0;
    jboolean ok = 0;
    const EditorNavigation *nav = &batch->navigation;
    jstring excerpt = NULL;
    // An optional trailing record belongs to the image, not a text field.
    int count = (n + 1 + batch->picture.changed) * STRIDE;
    jdoubleArray changes = (*env)->NewDoubleArray(env, count);
    if (!changes) goto done;
    jdouble data[(EDITOR_ROWS + 2) * STRIDE] = {0};
    if (batch->picture.changed) {
        const EditorPicture *p = &batch->picture;
        jdouble *image = data + (n + 1) * STRIDE;
        image[0] = p->tag;
        image[1] = p->token;
        image[3] = p->y;
        image[4] = p->width;
        image[5] = p->y + p->height;
    }
    // Only row zero can carry a window correction. Check it again at
    // installation, since a new scroll may arrive inside applyEditors.
    // Row zero has no identity or edit selection. Use its free fields for
    // the optional toolbar update. Zero preserves it and -1 removes it.
    if (batch->toolbar.changed) {
        const EditorToolbar *bar = &batch->toolbar;
        data[0] = bar->flags ? bar->flags : -1;
        data[1] = bar->x;
        data[10] = bar->y;
        data[11] = bar->split;
        data[12] = bar->right;
        data[13] = bar->bottom;
    }
    data[8] = batch->correct_offset;
    data[9] = batch->offset;
    for (int i = -1; i < n; ++i) {
        jdouble *row = data + (i + 1) * STRIDE;
        const EditorBox *box = i < 0 ? &batch->column : &batch->changes[i].box;
        if (box->changed) {
            row[2] = box->x;
            row[3] = box->y;
            row[4] = box->x + box->width;
            row[5] = box->y + box->height;
            row[6] = box->content_width;
            row[7] = box->content_height;
        }
        if (i < 0) continue;
        row[0] = batch->order.rows[i].key;
        row[1] = batch->order.rows[i].tag;
        if (!batch->changes[i].has_value) continue;
        const EditorValue *v = &batch->changes[i].value;
        row[8] = v->version;
        row[9] = v->start;
        row[10] = v->end;
        row[11] = v->marked_start;
        row[12] = v->marked_end;
        row[13] = v->focused;
        jstring text = (*env)->NewString(env, v->text, v->units);
        if (!text) goto done;
        (*env)->SetObjectArrayElement(env, values, i, text);
        (*env)->DeleteLocalRef(env, text);
        if ((*env)->ExceptionCheck(env)) goto done;
    }
    // Progress updates reuse the presented excerpt without crossing JNI again.
    if (nav->changed && nav->page && !nav->transaction && !nav->progress) {
        excerpt = (*env)->NewString(env, nav->text, nav->units);
        if (!excerpt) goto done;
    }
    (*env)->SetDoubleArrayRegion(env, changes, 0, count, data);
    if (!(*env)->ExceptionCheck(env)) {
        s->submitting = batch;
        ok = (*env)->CallBooleanMethod(env, s->peer, s->editors, (jboolean)batch->reordered,
                                       changes, values, batch->toolbar.paragraph, batch->toolbar.permille,
                                       (jint)batch->command_mask, nav->changed ? nav->page : -1,
                                       nav->drawer, nav->transaction, nav->progress, excerpt);
        s->submitting = NULL;
    }
done:
    if (excerpt) (*env)->DeleteLocalRef(env, excerpt);
    if (changes) (*env)->DeleteLocalRef(env, changes);
    (*env)->DeleteLocalRef(env, values);
    return !(*env)->ExceptionCheck(env) && ok;
}

static void detach(JNIEnv *env, Session *s) {
    Session **link = &sessions;
    while (*link != s) link = &(*link)->next;
    *link = s->next;
    (*env)->DeleteWeakGlobalRef(env, s->owner);
    free(s);
}

static jint attach(JNIEnv *env, jobject peer, jdouble width, jdouble height, jdouble scale,
                   Session *old, jobject previous) {
    for (Session *s = sessions; s; s = s->next)
        if ((*env)->IsSameObject(env, peer, s->owner)) return 0;
    Scope scope = {0};
    jclass cls = (*env)->GetObjectClass(env, peer);
    if (!cls) return 0;
    scope.measure = (*env)->GetMethodID(env, cls, "measure", "(Ljava/lang/String;D[D)[D");
    if (scope.measure) scope.retire = (*env)->GetMethodID(env, cls, "retire", "(I)V");
    if (scope.retire) scope.apply = (*env)->GetMethodID(env, cls, "apply", "(III[DII)Z");
    if (scope.apply) scope.editors = (*env)->GetMethodID(env, cls, "applyEditors", "(Z[D[Ljava/lang/String;IIIIIIDLjava/lang/String;)Z");
    if (scope.editors) scope.feedback = (*env)->GetMethodID(env, cls, "feedback", "()V");
    if (scope.feedback) scope.hold = (*env)->GetMethodID(env, cls, "canvasHold", "(I)V");
    if (scope.hold) scope.canvas = (*env)->GetMethodID(env, cls, "applyCanvas", "(II[DII[D[D)Z");
    (*env)->DeleteLocalRef(env, cls);
    if (!scope.canvas) return 0;
    Session *s = calloc(1, sizeof *s);
    if (!s) return 0;
    s->scope = scope;
    s->owner = (*env)->NewWeakGlobalRef(env, peer);
    s->host = (BasisHost){.context=&s->scope, .measure=measure, .rich=measure_runs, .release=retire,
                          .apply=(BASIS_EDITOR || BASIS_CANVAS) ? NULL : apply,
                          .apply_canvas=BASIS_CANVAS ? apply_canvas : NULL, .canvas_hold=canvas_hold,
                          .apply_editors=BASIS_EDITOR ? apply_editors : NULL, .feedback=feedback};
    int ok = 0;
    if (s->owner && old) {
        // Reconnect retires the old layout synchronously into the old pool.
        old->scope.env = env;
        old->scope.peer = previous;
        ok = basis_replace(&old->host, &s->host, width, height, scale);
        old->scope.env = NULL;
        old->scope.peer = NULL;
        if (ok) detach(env, old);
    } else if (s->owner) {
        ok = basis_open(&s->host, width, height, scale);
    }
    if (!ok) {
        if (s->owner) (*env)->DeleteWeakGlobalRef(env, s->owner);
        free(s);
        return 0;
    }
    s->next = sessions;
    sessions = s;
    return (jint)s->host.generation;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_open(
    JNIEnv *env, jobject peer, jdouble width, jdouble height, jdouble scale) {
    return attach(env, peer, width, height, scale, NULL, NULL);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_replace(
    JNIEnv *env, jobject peer, jobject previous, jint gen,
    jdouble width, jdouble height, jdouble scale) {
    Session *old = find(env, previous, gen);
    if (!old || old->scope.env) return 0;
    return attach(env, peer, width, height, scale, old, previous);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_viewport(
    JNIEnv *env, jobject peer, jint gen, jdouble width, jdouble height, jdouble scale) {
    Session *s = find(env, peer, gen);
    return s && basis_viewport(&s->host, width, height, scale);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_editorViewport(
    JNIEnv *env, jobject peer, jint gen, jdouble width, jdouble height, jdouble scale,
    jdouble left, jdouble top, jdouble right, jdouble bottom, jdouble keyboard) {
    Session *s = find(env, peer, gen);
    return s && basis_editor_viewport(&s->host, width, height, scale, left, top, right, bottom, keyboard);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_chartInput(
    JNIEnv *env, jobject peer, jint gen, jint tag, jint pointer, jint kind, jdouble x, jdouble y) {
    Session *s = find(env, peer, gen);
    return s ? canvas_input(&s->host, gen, tag, pointer, (CanvasInput)kind, x, y) : -1;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_buttonEvent(
    JNIEnv *env, jobject peer, jint gen, jint tag, jint sequence, jint kind) {
    Session *s = find(env, peer, gen);
    if (!s || (kind != BASIS_PRESS && kind != BASIS_CANCEL)) return 0;
    return basis_send_tagged(&s->host, (uint32_t)gen,
                             sequence ? (uint32_t)sequence : s->host.sequence + 1,
                             (uint32_t)tag, (BasisEvent)kind, NULL, 0);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_snapshot(
    JNIEnv *env, jobject peer, jint gen, jint tag, jint version, jstring text,
    jint start, jint end, jint mark, jint limit, jboolean focused) {
    Session *s = find(env, peer, gen);
    if (!s || !text) return 0;
    EditorValue v = {version, start, end, mark, limit, focused, (*env)->GetStringLength(env, text), {0}};
    if (v.units < 0 || v.units > EDITOR_UNITS) return 0;
    (*env)->GetStringRegion(env, text, 0, v.units, v.text);
    return !(*env)->ExceptionCheck(env) &&
           editor_send(&s->host, (uint32_t)gen, tag, EDITOR_SNAPSHOT, &v, 0);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_move(
    JNIEnv *env, jobject peer, jint gen, jint tag, jint destination) {
    Session *s = find(env, peer, gen);
    return s && editor_send(&s->host, (uint32_t)gen, tag, EDITOR_MOVE, NULL, destination);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_picture(
    JNIEnv *env, jobject peer, jint gen, jint tag, jint request, jboolean completed, jint width, jint height) {
    Session *s = find(env, peer, gen);
    return s && editor_picture(&s->host, s->host.instance, (uint32_t)gen, tag,
                               completed ? EDITOR_DECODED : EDITOR_REQUEST, request, width, height);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_fontScale(
    JNIEnv *env, jobject peer, jint gen, jint permille) {
    Session *s = find(env, peer, gen);
    return s && editor_send(&s->host, (uint32_t)gen, 0, EDITOR_FONTSCALE, NULL, permille);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_documentEvent(
    JNIEnv *env, jobject peer, jint gen, jint event) {
    Session *s = find(env, peer, gen);
    return s && editor_send(&s->host, (uint32_t)gen, 0, (EditorEvent)event, NULL, 0);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_back(
    JNIEnv *env, jobject peer, jint gen, jint page, jint event, jint transaction, jdouble progress, jint sequence) {
    Session *s = find(env, peer, gen);
    return s && editor_back_at(&s->host, s->host.instance, (uint32_t)gen, page,
                               (EditorEvent)event, transaction, progress, (uint32_t)sequence);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_scroll(
    JNIEnv *env, jobject peer, jint gen, jdouble offset) {
    Session *s = find(env, peer, gen);
    return s && editor_scroll(&s->host, (uint32_t)gen, offset);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_offsetCurrent(
    JNIEnv *env, jobject peer, jint gen) {
    Session *s = find(env, peer, gen);
    return s && s->scope.submitting && editor_offset_applies(&s->host, s->scope.submitting);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_nextWindow(
    JNIEnv *env, jobject peer, jint gen, jint count) {
#if BASIS_EDITOR_REPLAY
    Session *s = find(env, peer, gen);
    return s && !s->scope.env && (count > 3 || count < -3) && basis_editor_fixture(0, count);
#else
    (void)env; (void)peer; (void)gen; (void)count;
    return 0;
#endif
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_fixture(
    JNIEnv *env, jobject peer, jint gen, jint action) {
#if BASIS_EDITOR_REPLAY
    Session *s = find(env, peer, gen);
    if (!s || s->scope.env) return 0;
    if (action >= -3 && action < 0) return basis_editor_fixture(0, -action);
    return basis_editor_fixture(s->host.instance, action);
#else
    (void)env; (void)peer; (void)gen; (void)action;
    return 0;
#endif
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_sessions(JNIEnv *env, jobject peer) {
    (void)env;
    (void)peer;
    jint count = 0;
    for (Session *s = sessions; s; s = s->next) count++;
    return count;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_send(
    JNIEnv *env, jobject peer, jint gen, jint kind, jstring text) {
    Session *s = find(env, peer, gen);
    if (!s) return 0;
    if (!text) return basis_send(&s->host, (BasisEvent)kind, NULL, 0);
    jsize n = (*env)->GetStringLength(env, text);
    if (kind != BASIS_CAPTION || n < 1 || n > 64) return 0;
    jchar chars[64];
    (*env)->GetStringRegion(env, text, 0, n, chars);
    return !(*env)->ExceptionCheck(env) && basis_send(&s->host, BASIS_CAPTION, chars, n);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_stat(
    JNIEnv *env, jobject peer, jint gen, jint field) {
    Session *s = find(env, peer, gen);
    return s && field >= 0 && (field < BASIS_STAT_COUNT || BASIS_EDITOR ||
            (BASIS_CANVAS && field < CANVAS_STAT_COUNT)) ? basis_stat(s->host.instance, field) : -1;
}

static jboolean invoke(JNIEnv *env, jobject peer, jint gen, int closing) {
    Session *s = find(env, peer, gen);
    if (!s || s->scope.env) return 0;
    s->scope.env = env;
    s->scope.peer = peer;
    int ok = closing ? basis_close(&s->host) : basis_tick(&s->host);
    s->scope.env = NULL;
    s->scope.peer = NULL;
    // A failed cleanup diagnostic can still mean the host was detached.
    if (closing && !s->host.generation) {
        detach(env, s);
    }
    return ok;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_tick(JNIEnv *env, jobject peer, jint gen) {
    return invoke(env, peer, gen, 0);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_close(JNIEnv *env, jobject peer, jint gen) {
    return invoke(env, peer, gen, 1);
}
