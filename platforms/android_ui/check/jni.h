// Compile-only subset of JNI C signatures for hosts without Android/JDK.
// Intentionally no vtable offsets or implementation. Never include in the APK.
#include <stdint.h>
#ifndef CHECK_UI_JNI_H
#define CHECK_UI_JNI_H
#define JNIEXPORT
#define JNICALL
#define JNI_OK 0
#define JNI_EDETACHED (-2)
#define JNI_VERSION_1_6 0x00010006
typedef uint8_t jboolean;
typedef int8_t jbyte;
typedef uint16_t jchar;
typedef int32_t jint;
typedef jint jsize;
typedef double jdouble;
typedef struct _jobject *jobject;
typedef jobject jweak, jclass, jstring, jarray, jbyteArray, jintArray, jdoubleArray, jobjectArray;
typedef struct _jmethodID *jmethodID;
typedef const struct JNINativeInterface *JNIEnv;
typedef const struct JNIInvokeInterface *JavaVM;
struct JNIInvokeInterface {
    jint (*DestroyJavaVM)(JavaVM *);
    jint (*AttachCurrentThread)(JavaVM *, JNIEnv **, void *);
    jint (*DetachCurrentThread)(JavaVM *);
    jint (*GetEnv)(JavaVM *, void **, jint);
};
struct JNINativeInterface {
    jweak (*NewWeakGlobalRef)(JNIEnv *, jobject);
    void (*DeleteWeakGlobalRef)(JNIEnv *, jweak);
    jobject (*NewLocalRef)(JNIEnv *, jobject);
    jboolean (*IsSameObject)(JNIEnv *, jobject, jobject);
    jboolean (*ExceptionCheck)(JNIEnv *);
    void (*ExceptionClear)(JNIEnv *);
    jint (*GetJavaVM)(JNIEnv *, JavaVM **);
    jstring (*NewString)(JNIEnv *, const jchar *, jsize);
    jobject (*CallObjectMethod)(JNIEnv *, jobject, jmethodID, ...);
    void (*DeleteLocalRef)(JNIEnv *, jobject);
    jsize (*GetArrayLength)(JNIEnv *, jarray);
    void (*GetDoubleArrayRegion)(JNIEnv *, jdoubleArray, jsize, jsize, jdouble *);
    void (*CallVoidMethod)(JNIEnv *, jobject, jmethodID, ...);
    jdoubleArray (*NewDoubleArray)(JNIEnv *, jsize);
    void (*SetDoubleArrayRegion)(JNIEnv *, jdoubleArray, jsize, jsize, const jdouble *);
    jbyteArray (*NewByteArray)(JNIEnv *, jsize);
    void (*SetByteArrayRegion)(JNIEnv *, jbyteArray, jsize, jsize, const jbyte *);
    void (*GetByteArrayRegion)(JNIEnv *, jbyteArray, jsize, jsize, jbyte *);
    jintArray (*NewIntArray)(JNIEnv *, jsize);
    void (*SetIntArrayRegion)(JNIEnv *, jintArray, jsize, jsize, const jint *);
    void (*GetIntArrayRegion)(JNIEnv *, jintArray, jsize, jsize, jint *);
    jboolean (*CallBooleanMethod)(JNIEnv *, jobject, jmethodID, ...);
    jclass (*GetObjectClass)(JNIEnv *, jobject);
    jmethodID (*GetMethodID)(JNIEnv *, jclass, const char *, const char *);
    jsize (*GetStringLength)(JNIEnv *, jstring);
    void (*GetStringRegion)(JNIEnv *, jstring, jsize, jsize, jchar *);
};
#endif
