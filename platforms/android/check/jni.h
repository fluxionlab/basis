// Compile-only subset of JNI C signatures for hosts without Android/JDK.
// Intentionally no vtable offsets or implementation. Never include in the APK.
#include <stdint.h>
#ifndef CHECK_JNI_H
#define CHECK_JNI_H
#define JNIEXPORT
#define JNICALL
typedef uint8_t jboolean;
typedef uint16_t jchar;
typedef int32_t jint;
typedef jint jsize;
typedef double jdouble;
typedef struct _jobject *jobject;
typedef jobject jweak, jclass, jstring, jarray, jdoubleArray, jobjectArray;
typedef struct _jmethodID *jmethodID;
typedef const struct JNINativeInterface *JNIEnv;
struct JNINativeInterface {
    jweak (*NewWeakGlobalRef)(JNIEnv *, jobject);
    void (*DeleteWeakGlobalRef)(JNIEnv *, jweak);
    jboolean (*IsSameObject)(JNIEnv *, jobject, jobject);
    jboolean (*ExceptionCheck)(JNIEnv *);
    jstring (*NewString)(JNIEnv *, const jchar *, jsize);
    jobject (*CallObjectMethod)(JNIEnv *, jobject, jmethodID, ...);
    void (*DeleteLocalRef)(JNIEnv *, jobject);
    jsize (*GetArrayLength)(JNIEnv *, jarray);
    void (*GetDoubleArrayRegion)(JNIEnv *, jdoubleArray, jsize, jsize, jdouble *);
    void (*CallVoidMethod)(JNIEnv *, jobject, jmethodID, ...);
    jdoubleArray (*NewDoubleArray)(JNIEnv *, jsize);
    void (*SetDoubleArrayRegion)(JNIEnv *, jdoubleArray, jsize, jsize, const jdouble *);
    jboolean (*CallBooleanMethod)(JNIEnv *, jobject, jmethodID, ...);
    jclass (*FindClass)(JNIEnv *, const char *);
    jobjectArray (*NewObjectArray)(JNIEnv *, jsize, jclass, jobject);
    void (*SetObjectArrayElement)(JNIEnv *, jobjectArray, jsize, jobject);
    jclass (*GetObjectClass)(JNIEnv *, jobject);
    jmethodID (*GetMethodID)(JNIEnv *, jclass, const char *, const char *);
    jsize (*GetStringLength)(JNIEnv *, jstring);
    void (*GetStringRegion)(JNIEnv *, jstring, jsize, jsize, jchar *);
};
#endif
