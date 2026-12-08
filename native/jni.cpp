#include <jni.h>
#include "collision.hpp"
extern "C" JNIEXPORT jstring JNICALL
Java_tj_sandstorm_game_NativeBridge_nativeSeparate(JNIEnv* env, jclass, jstring packed) {
    if (!packed || env->GetStringUTFLength(packed) > 65536) return env->NewStringUTF("");
    const char* input=env->GetStringUTFChars(packed,nullptr);
    if (!input) return nullptr;
    std::string copy(input);
    env->ReleaseStringUTFChars(packed,input);
    try { return env->NewStringUTF(sandstorm::separate_packed(copy).c_str()); }
    catch (...) { return env->NewStringUTF(""); }
}
