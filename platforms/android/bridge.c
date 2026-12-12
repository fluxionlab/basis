#include "basis.h"
#include <jni.h>
#include <stdlib.h>
#include "lab_fluxion_basis_Native.h"

_Static_assert(sizeof(jint) == 4 && sizeof(jchar) == 2 && sizeof(jdouble) == 8, "JNI ABI");

typedef struct {
    JNIEnv *env;
    jobject peer;
    jmethodID measure, retire, apply;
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

static BasisShape measure(void *context, const uint16_t *chars, int32_t length, double size) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if ((*env)->ExceptionCheck(env)) return (BasisShape){0};
    jstring text = (*env)->NewString(env, chars, length);
    if (!text) return (BasisShape){0};
    jdoubleArray result = (*env)->CallObjectMethod(env, s->peer, s->measure, text, size);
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

static void retire(void *context, int32_t id) {
    Scope *s = context;
    JNIEnv *env = s->env;
    if (!(*env)->ExceptionCheck(env)) (*env)->CallVoidMethod(env, s->peer, s->retire, id);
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
    scope.measure = (*env)->GetMethodID(env, cls, "measure", "(Ljava/lang/String;D)[D");
    if (scope.measure) scope.retire = (*env)->GetMethodID(env, cls, "retire", "(I)V");
    if (scope.retire) scope.apply = (*env)->GetMethodID(env, cls, "apply", "(III[DII)Z");
    (*env)->DeleteLocalRef(env, cls);
    if (!scope.measure || !scope.retire || !scope.apply) return 0;
    Session *s = calloc(1, sizeof *s);
    if (!s) return 0;
    s->scope = scope;
    s->owner = (*env)->NewWeakGlobalRef(env, peer);
    s->host = (BasisHost){.context=&s->scope, .measure=measure, .release=retire, .apply=apply};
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

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_buttonEvent(
    JNIEnv *env, jobject peer, jint gen, jint tag, jint sequence, jint kind) {
    Session *s = find(env, peer, gen);
    if (!s || (kind != BASIS_PRESS && kind != BASIS_CANCEL)) return 0;
    return basis_send_tagged(&s->host, (uint32_t)gen,
                             sequence ? (uint32_t)sequence : s->host.sequence + 1,
                             (uint32_t)tag, (BasisEvent)kind, NULL, 0);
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
    return s && field >= 0 && field < BASIS_STAT_COUNT ? basis_stat(s->host.instance, field) : -1;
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
