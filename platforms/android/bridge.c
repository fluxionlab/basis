#include "basis.h"
#include <jni.h>
#include "lab_fluxion_basis_Native.h"

_Static_assert(sizeof(jint) == 4 && sizeof(jchar) == 2 && sizeof(jdouble) == 8, "JNI ABI");

typedef struct {
    JNIEnv *env;
    jobject peer;
    jmethodID measure, retire, apply;
} Scope;

// The common C host supports one live mount. Only borrow the Java receiver and
// environment on the stack of the synchronous operation that needs callbacks.
static Scope scope;
static BasisHost host;
static jint active;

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
        ok = (*env)->CallBooleanMethod(env, s->peer, s->apply, (jint)batch->changed,
                                       batch->views[BASIS_LABEL].paragraph, ink, boxes);
    }
    (*env)->DeleteLocalRef(env, boxes);
    return !(*env)->ExceptionCheck(env) && ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_open(
    JNIEnv *env, jobject peer, jdouble width, jdouble height, jdouble scale) {
    if (active) return 0;
    scope = (Scope){0};
    jclass cls = (*env)->GetObjectClass(env, peer);
    if (!cls) return 0;
    scope.measure = (*env)->GetMethodID(env, cls, "measure", "(Ljava/lang/String;D)[D");
    if (scope.measure) scope.retire = (*env)->GetMethodID(env, cls, "retire", "(I)V");
    if (scope.retire) scope.apply = (*env)->GetMethodID(env, cls, "apply", "(III[D)Z");
    (*env)->DeleteLocalRef(env, cls);
    if (!scope.measure || !scope.retire || !scope.apply) return 0;
    host = (BasisHost){.context=&scope, .measure=measure, .release=retire, .apply=apply};
    if (!basis_open(&host, width, height, scale)) return 0;
    active = (jint)host.generation;
    return active;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_send(
    JNIEnv *env, jobject peer, jint gen, jint kind, jstring text) {
    (void)peer;
    if (!active || gen != active) return 0;
    if (!text) return basis_send(&host, (BasisEvent)kind, NULL, 0);
    jsize n = (*env)->GetStringLength(env, text);
    if (kind != BASIS_CAPTION || n < 1 || n > 64) return 0;
    jchar chars[64];
    (*env)->GetStringRegion(env, text, 0, n, chars);
    return !(*env)->ExceptionCheck(env) && basis_send(&host, BASIS_CAPTION, chars, n);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_Native_stat(
    JNIEnv *env, jobject peer, jint gen, jint field) {
    (void)env; (void)peer;
    return active && gen == active && field >= 0 && field < BASIS_STAT_COUNT ? basis_stat(field) : -1;
}

static jboolean invoke(JNIEnv *env, jobject peer, jint gen, int closing) {
    if (!active || active != gen || scope.env) return 0;
    scope.env = env;
    scope.peer = peer;
    int ok = closing ? basis_close(&host) : basis_tick(&host);
    scope.env = NULL;
    scope.peer = NULL;
    if (closing) {
        active = 0;
        scope = (Scope){0};
    }
    return ok;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_tick(JNIEnv *env, jobject peer, jint gen) {
    return invoke(env, peer, gen, 0);
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_Native_close(JNIEnv *env, jobject peer, jint gen) {
    return invoke(env, peer, gen, 1);
}
