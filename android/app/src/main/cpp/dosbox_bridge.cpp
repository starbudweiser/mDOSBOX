#include <jni.h>
#include <dlfcn.h>
#include <android/log.h>
#include <atomic>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <deque>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

#include "libretro.h"

#define LOG_TAG "mDOSBOX"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

// Pointeurs vers les symboles libretro de libdosbox_pure.so
struct CoreAPI {
    void* handle = nullptr;
    void (*retro_init)() = nullptr;
    void (*retro_deinit)() = nullptr;
    void (*retro_set_environment)(retro_environment_t) = nullptr;
    void (*retro_set_video_refresh)(retro_video_refresh_t) = nullptr;
    void (*retro_set_audio_sample)(retro_audio_sample_t) = nullptr;
    void (*retro_set_audio_sample_batch)(retro_audio_sample_batch_t) = nullptr;
    void (*retro_set_input_poll)(retro_input_poll_t) = nullptr;
    void (*retro_set_input_state)(retro_input_state_t) = nullptr;
    bool (*retro_load_game)(const retro_game_info*) = nullptr;
    void (*retro_unload_game)() = nullptr;
    void (*retro_run)() = nullptr;
    void (*retro_get_system_av_info)(retro_system_av_info*) = nullptr;
    void (*retro_set_controller_port_device)(unsigned, unsigned) = nullptr;
    size_t (*retro_serialize_size)() = nullptr;
    bool (*retro_serialize)(void*, size_t) = nullptr;
    bool (*retro_unserialize)(const void*, size_t) = nullptr;
};

CoreAPI g_core;
std::mutex g_coreMutex;
bool g_initialized = false;
bool g_gameLoaded = false;
std::atomic<bool> g_shutdownRequested{false};

std::string g_systemDir;
std::string g_saveDir;
std::string g_libPath;
std::unordered_map<std::string, std::string> g_options;
std::atomic<bool> g_optionsDirty{false};
retro_pixel_format g_pixelFormat = RETRO_PIXEL_FORMAT_XRGB8888;
retro_keyboard_event_t g_keyboardCallback = nullptr;

// Logs récents pour l'UI Kotlin
std::mutex g_logMutex;
std::deque<std::string> g_logs;

void appendLog(const char* prefix, const char* msg) {
    std::lock_guard<std::mutex> lock(g_logMutex);
    std::string line = std::string(prefix) + msg;
    while (!line.empty() && (line.back() == '\n' || line.back() == '\r')) line.pop_back();
    if (!line.empty()) {
        g_logs.push_back(line);
        if (g_logs.size() > 300) g_logs.pop_front();
    }
}

void retroLogPrintf(enum retro_log_level level, const char* fmt, ...) {
    char buf[1024];
    va_list args;
    va_start(args, fmt);
    vsnprintf(buf, sizeof(buf), fmt, args);
    va_end(args);
    int prio = ANDROID_LOG_INFO;
    const char* pfx = "[INFO] ";
    if (level == RETRO_LOG_WARN) { prio = ANDROID_LOG_WARN; pfx = "[WARN] "; }
    else if (level == RETRO_LOG_ERROR) { prio = ANDROID_LOG_ERROR; pfx = "[ERR] "; }
    else if (level == RETRO_LOG_DEBUG) { prio = ANDROID_LOG_DEBUG; pfx = "[DBG] "; }
    __android_log_print(prio, LOG_TAG, "%s", buf);
    if (level >= RETRO_LOG_INFO) appendLog(pfx, buf);
}

// Frame vidéo RGBA8888 partagée avec le renderer Android
std::mutex g_videoMutex;
std::vector<uint8_t> g_videoRGBA;
unsigned g_videoWidth = 320;
unsigned g_videoHeight = 200;
float g_aspectRatio = 4.0f / 3.0f;
double g_fps = 60.0;
double g_sampleRate = 48000.0;
uint64_t g_frameCounter = 0;

// Ring buffer audio PCM16 stéréo
std::mutex g_audioMutex;
std::vector<int16_t> g_audioQueue;
constexpr size_t MAX_AUDIO_SAMPLES = 48000 * 2 / 4; // 250 ms max

// État des entrées (stylet EMR / souris / pad / clavier)
std::mutex g_inputMutex;
int16_t g_pointerX = 0;       // -32767..32767
int16_t g_pointerY = 0;       // -32767..32767
bool g_pointerPressed = false;
float g_mouseDeltaX = 0.0f;
float g_mouseDeltaY = 0.0f;
bool g_mouseLeft = false;
bool g_mouseRight = false;
bool g_mouseMiddle = false;
uint32_t g_joypadMask = 0;
std::unordered_map<unsigned, bool> g_keyStates;

struct PendingKeyEvent {
    bool down;
    unsigned keycode;
    uint32_t character;
    uint16_t modifiers;
};
std::deque<PendingKeyEvent> g_pendingKeys;

bool environmentCallback(unsigned cmd, void* data) {
    switch (cmd) {
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
            if (!data) return false;
            auto fmt = *static_cast<retro_pixel_format*>(data);
            if (fmt == RETRO_PIXEL_FORMAT_XRGB8888 || fmt == RETRO_PIXEL_FORMAT_RGB565 || fmt == RETRO_PIXEL_FORMAT_0RGB1555) {
                g_pixelFormat = fmt;
                return true;
            }
            return false;
        }
        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY: {
            *static_cast<const char**>(data) = g_systemDir.c_str();
            return true;
        }
        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY: {
            *static_cast<const char**>(data) = g_saveDir.c_str();
            return true;
        }
        case RETRO_ENVIRONMENT_GET_LIBRETRO_PATH: {
            *static_cast<const char**>(data) = g_libPath.c_str();
            return true;
        }
        case RETRO_ENVIRONMENT_GET_CAN_DUPE: {
            *static_cast<bool*>(data) = true;
            return true;
        }
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE: {
            auto* cb = static_cast<retro_log_callback*>(data);
            cb->log = retroLogPrintf;
            return true;
        }
        case RETRO_ENVIRONMENT_SET_KEYBOARD_CALLBACK: {
            if (!data) return false;
            g_keyboardCallback = static_cast<retro_keyboard_callback*>(data)->callback;
            return true;
        }
        case RETRO_ENVIRONMENT_GET_VARIABLE: {
            if (!data) return false;
            auto* var = static_cast<retro_variable*>(data);
            if (!var->key) return false;
            auto it = g_options.find(var->key);
            if (it != g_options.end()) {
                var->value = it->second.c_str();
                return true;
            }
            var->value = nullptr;
            return false;
        }
        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE: {
            bool dirty = g_optionsDirty.exchange(false);
            *static_cast<bool*>(data) = dirty;
            return true;
        }
        case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION: {
            *static_cast<unsigned*>(data) = 0; // force l'API rétrocompatible GET_VARIABLE
            return true;
        }
        case RETRO_ENVIRONMENT_SET_VARIABLES:
        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
        case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
        case RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME:
        case RETRO_ENVIRONMENT_SET_PERFORMANCE_LEVEL:
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_DISPLAY:
        case RETRO_ENVIRONMENT_SET_MESSAGE:
            return true;
        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO: {
            if (data) {
                auto* av = static_cast<retro_system_av_info*>(data);
                std::lock_guard<std::mutex> lock(g_videoMutex);
                if (av->geometry.aspect_ratio > 0.1f) g_aspectRatio = av->geometry.aspect_ratio;
                if (av->timing.fps > 1.0) g_fps = av->timing.fps;
                if (av->timing.sample_rate > 1000.0) g_sampleRate = av->timing.sample_rate;
            }
            return true;
        }
        case RETRO_ENVIRONMENT_SET_GEOMETRY: {
            if (data) {
                auto* geo = static_cast<retro_game_geometry*>(data);
                std::lock_guard<std::mutex> lock(g_videoMutex);
                if (geo->aspect_ratio > 0.1f) g_aspectRatio = geo->aspect_ratio;
            }
            return true;
        }
        case RETRO_ENVIRONMENT_SHUTDOWN: {
            g_shutdownRequested.store(true);
            return true;
        }
        default:
            return false;
    }
}

void videoRefreshCallback(const void* data, unsigned width, unsigned height, size_t pitch) {
    if (!data || width == 0 || height == 0) return;

    std::lock_guard<std::mutex> lock(g_videoMutex);
    g_videoWidth = width;
    g_videoHeight = height;
    g_videoRGBA.resize(static_cast<size_t>(width) * height * 4);
    uint8_t* dst = g_videoRGBA.data();
    const uint8_t* srcBase = static_cast<const uint8_t*>(data);

    if (g_pixelFormat == RETRO_PIXEL_FORMAT_XRGB8888) {
        for (unsigned y = 0; y < height; ++y) {
            const uint32_t* row = reinterpret_cast<const uint32_t*>(srcBase + y * pitch);
            uint8_t* out = dst + static_cast<size_t>(y) * width * 4;
            for (unsigned x = 0; x < width; ++x) {
                uint32_t p = row[x];
                out[x * 4 + 0] = static_cast<uint8_t>((p >> 16) & 0xFF);
                out[x * 4 + 1] = static_cast<uint8_t>((p >> 8) & 0xFF);
                out[x * 4 + 2] = static_cast<uint8_t>(p & 0xFF);
                out[x * 4 + 3] = 0xFF;
            }
        }
    } else if (g_pixelFormat == RETRO_PIXEL_FORMAT_RGB565) {
        for (unsigned y = 0; y < height; ++y) {
            const uint16_t* row = reinterpret_cast<const uint16_t*>(srcBase + y * pitch);
            uint8_t* out = dst + static_cast<size_t>(y) * width * 4;
            for (unsigned x = 0; x < width; ++x) {
                uint16_t p = row[x];
                uint8_t r = static_cast<uint8_t>(((p >> 11) & 0x1F) * 255 / 31);
                uint8_t g = static_cast<uint8_t>(((p >> 5) & 0x3F) * 255 / 63);
                uint8_t b = static_cast<uint8_t>((p & 0x1F) * 255 / 31);
                out[x * 4 + 0] = r;
                out[x * 4 + 1] = g;
                out[x * 4 + 2] = b;
                out[x * 4 + 3] = 0xFF;
            }
        }
    } else {
        for (unsigned y = 0; y < height; ++y) {
            const uint16_t* row = reinterpret_cast<const uint16_t*>(srcBase + y * pitch);
            uint8_t* out = dst + static_cast<size_t>(y) * width * 4;
            for (unsigned x = 0; x < width; ++x) {
                uint16_t p = row[x];
                uint8_t r = static_cast<uint8_t>(((p >> 10) & 0x1F) * 255 / 31);
                uint8_t g = static_cast<uint8_t>(((p >> 5) & 0x1F) * 255 / 31);
                uint8_t b = static_cast<uint8_t>((p & 0x1F) * 255 / 31);
                out[x * 4 + 0] = r;
                out[x * 4 + 1] = g;
                out[x * 4 + 2] = b;
                out[x * 4 + 3] = 0xFF;
            }
        }
    }
    ++g_frameCounter;
}

void audioSampleCallback(int16_t left, int16_t right) {
    std::lock_guard<std::mutex> lock(g_audioMutex);
    if (g_audioQueue.size() + 2 <= MAX_AUDIO_SAMPLES) {
        g_audioQueue.push_back(left);
        g_audioQueue.push_back(right);
    }
}

size_t audioSampleBatchCallback(const int16_t* data, size_t frames) {
    if (!data || frames == 0) return frames;
    std::lock_guard<std::mutex> lock(g_audioMutex);
    size_t samples = frames * 2;
    if (g_audioQueue.size() + samples > MAX_AUDIO_SAMPLES) {
        size_t overflow = (g_audioQueue.size() + samples) - MAX_AUDIO_SAMPLES;
        if (overflow >= g_audioQueue.size()) g_audioQueue.clear();
        else g_audioQueue.erase(g_audioQueue.begin(), g_audioQueue.begin() + overflow);
    }
    g_audioQueue.insert(g_audioQueue.end(), data, data + samples);
    return frames;
}

void inputPollCallback() {
    // Les événements clavier en attente sont livrés sur le thread émulation avant retro_run.
}

int16_t inputStateCallback(unsigned port, unsigned device, unsigned index, unsigned id) {
    if (port != 0) return 0;
    std::lock_guard<std::mutex> lock(g_inputMutex);
    switch (device) {
        case RETRO_DEVICE_JOYPAD:
            if (id < 16) return ((g_joypadMask >> id) & 1U) ? 1 : 0;
            return 0;
        case RETRO_DEVICE_MOUSE:
            switch (id) {
                case RETRO_DEVICE_ID_MOUSE_X: {
                    int16_t v = static_cast<int16_t>(std::lround(g_mouseDeltaX));
                    g_mouseDeltaX = 0.0f;
                    return v;
                }
                case RETRO_DEVICE_ID_MOUSE_Y: {
                    int16_t v = static_cast<int16_t>(std::lround(g_mouseDeltaY));
                    g_mouseDeltaY = 0.0f;
                    return v;
                }
                case RETRO_DEVICE_ID_MOUSE_LEFT: return g_mouseLeft ? 1 : 0;
                case RETRO_DEVICE_ID_MOUSE_RIGHT: return g_mouseRight ? 1 : 0;
                case RETRO_DEVICE_ID_MOUSE_MIDDLE: return g_mouseMiddle ? 1 : 0;
                default: return 0;
            }
        case RETRO_DEVICE_POINTER:
            if (index != 0) return 0;
            switch (id) {
                case RETRO_DEVICE_ID_POINTER_X: return g_pointerX;
                case RETRO_DEVICE_ID_POINTER_Y: return g_pointerY;
                case RETRO_DEVICE_ID_POINTER_PRESSED: return g_pointerPressed ? 1 : 0;
                case RETRO_DEVICE_ID_POINTER_COUNT: return g_pointerPressed ? 1 : 0;
                default: return 0;
            }
        case RETRO_DEVICE_KEYBOARD: {
            auto it = g_keyStates.find(id);
            return (it != g_keyStates.end() && it->second) ? 1 : 0;
        }
        default:
            return 0;
    }
}

template <typename T>
bool loadSym(void* handle, const char* name, T& out) {
    out = reinterpret_cast<T>(dlsym(handle, name));
    if (!out) {
        LOGE("Symbole libretro manquant : %s", name);
        return false;
    }
    return true;
}

} // namespace

extern "C" {

JNIEXPORT jboolean JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeLoadCore(
    JNIEnv* env, jobject, jstring corePath, jstring systemDir, jstring saveDir
) {
    std::lock_guard<std::mutex> lock(g_coreMutex);
    const char* cCore = env->GetStringUTFChars(corePath, nullptr);
    const char* cSys = env->GetStringUTFChars(systemDir, nullptr);
    const char* cSav = env->GetStringUTFChars(saveDir, nullptr);
    g_libPath = cCore;
    g_systemDir = cSys;
    g_saveDir = cSav;
    env->ReleaseStringUTFChars(corePath, cCore);
    env->ReleaseStringUTFChars(systemDir, cSys);
    env->ReleaseStringUTFChars(saveDir, cSav);

    if (g_core.handle) {
        return JNI_TRUE;
    }

    g_core.handle = dlopen(g_libPath.c_str(), RTLD_LAZY);
    if (!g_core.handle) {
        LOGE("dlopen(%s) échoué : %s", g_libPath.c_str(), dlerror());
        appendLog("[ERR] ", dlerror());
        return JNI_FALSE;
    }

    bool ok = true;
    ok &= loadSym(g_core.handle, "retro_init", g_core.retro_init);
    ok &= loadSym(g_core.handle, "retro_deinit", g_core.retro_deinit);
    ok &= loadSym(g_core.handle, "retro_set_environment", g_core.retro_set_environment);
    ok &= loadSym(g_core.handle, "retro_set_video_refresh", g_core.retro_set_video_refresh);
    ok &= loadSym(g_core.handle, "retro_set_audio_sample", g_core.retro_set_audio_sample);
    ok &= loadSym(g_core.handle, "retro_set_audio_sample_batch", g_core.retro_set_audio_sample_batch);
    ok &= loadSym(g_core.handle, "retro_set_input_poll", g_core.retro_set_input_poll);
    ok &= loadSym(g_core.handle, "retro_set_input_state", g_core.retro_set_input_state);
    ok &= loadSym(g_core.handle, "retro_load_game", g_core.retro_load_game);
    ok &= loadSym(g_core.handle, "retro_unload_game", g_core.retro_unload_game);
    ok &= loadSym(g_core.handle, "retro_run", g_core.retro_run);
    ok &= loadSym(g_core.handle, "retro_get_system_av_info", g_core.retro_get_system_av_info);
    ok &= loadSym(g_core.handle, "retro_set_controller_port_device", g_core.retro_set_controller_port_device);
    ok &= loadSym(g_core.handle, "retro_serialize_size", g_core.retro_serialize_size);
    ok &= loadSym(g_core.handle, "retro_serialize", g_core.retro_serialize);
    ok &= loadSym(g_core.handle, "retro_unserialize", g_core.retro_unserialize);

    if (!ok) {
        dlclose(g_core.handle);
        g_core.handle = nullptr;
        return JNI_FALSE;
    }

    g_core.retro_set_environment(environmentCallback);
    g_core.retro_set_video_refresh(videoRefreshCallback);
    g_core.retro_set_audio_sample(audioSampleCallback);
    g_core.retro_set_audio_sample_batch(audioSampleBatchCallback);
    g_core.retro_set_input_poll(inputPollCallback);
    g_core.retro_set_input_state(inputStateCallback);
    g_core.retro_init();
    g_initialized = true;
    LOGI("Cœur libdosbox_pure.so initialisé.");
    return JNI_TRUE;
}

JNIEXPORT void JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeSetOption(
    JNIEnv* env, jobject, jstring key, jstring value
) {
    const char* k = env->GetStringUTFChars(key, nullptr);
    const char* v = env->GetStringUTFChars(value, nullptr);
    g_options[k] = v;
    g_optionsDirty.store(true);
    env->ReleaseStringUTFChars(key, k);
    env->ReleaseStringUTFChars(value, v);
}

JNIEXPORT jboolean JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeStartGame(
    JNIEnv* env, jobject, jstring contentPath
) {
    std::lock_guard<std::mutex> lock(g_coreMutex);
    if (!g_initialized) return JNI_FALSE;
    if (g_gameLoaded) {
        g_core.retro_unload_game();
        g_gameLoaded = false;
    }
    g_shutdownRequested.store(false);
    {
        std::lock_guard<std::mutex> al(g_audioMutex);
        g_audioQueue.clear();
    }

    const char* cPath = env->GetStringUTFChars(contentPath, nullptr);
    std::string pathStr = cPath;
    env->ReleaseStringUTFChars(contentPath, cPath);

    retro_game_info info{};
    info.path = pathStr.empty() ? nullptr : pathStr.c_str();
    info.data = nullptr;
    info.size = 0;
    info.meta = nullptr;

    bool loaded = g_core.retro_load_game(pathStr.empty() ? nullptr : &info);
    if (!loaded) {
        LOGE("retro_load_game échoué pour : %s", pathStr.c_str());
        appendLog("[ERR] ", ("Impossible de charger " + pathStr).c_str());
        return JNI_FALSE;
    }

    g_gameLoaded = true;
    retro_system_av_info av{};
    g_core.retro_get_system_av_info(&av);
    {
        std::lock_guard<std::mutex> vl(g_videoMutex);
        if (av.geometry.aspect_ratio > 0.1f) g_aspectRatio = av.geometry.aspect_ratio;
        if (av.timing.fps > 1.0) g_fps = av.timing.fps;
        if (av.timing.sample_rate > 1000.0) g_sampleRate = av.timing.sample_rate;
    }
    g_core.retro_set_controller_port_device(0, RETRO_DEVICE_JOYPAD);
    LOGI("Jeu chargé : %s (fps=%.2f, audio=%.0f Hz)", pathStr.c_str(), g_fps, g_sampleRate);
    return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeStepFrame(JNIEnv*, jobject) {
    std::lock_guard<std::mutex> lock(g_coreMutex);
    if (!g_gameLoaded || g_shutdownRequested.load()) return JNI_FALSE;

    if (g_keyboardCallback) {
        std::deque<PendingKeyEvent> batch;
        {
            std::lock_guard<std::mutex> il(g_inputMutex);
            batch.swap(g_pendingKeys);
        }
        for (const auto& ev : batch) {
            g_keyboardCallback(ev.down, ev.keycode, ev.character, ev.modifiers);
        }
    }

    g_core.retro_run();
    return g_shutdownRequested.load() ? JNI_FALSE : JNI_TRUE;
}

JNIEXPORT void JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeStopGame(JNIEnv*, jobject) {
    std::lock_guard<std::mutex> lock(g_coreMutex);
    if (g_gameLoaded) {
        g_core.retro_unload_game();
        g_gameLoaded = false;
    }
    g_shutdownRequested.store(false);
}

JNIEXPORT jintArray JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeCopyVideoInfo(JNIEnv* env, jobject) {
    std::lock_guard<std::mutex> lock(g_videoMutex);
    jint out[4] = {
        static_cast<jint>(g_videoWidth),
        static_cast<jint>(g_videoHeight),
        static_cast<jint>(g_frameCounter & 0x7FFFFFFF),
        static_cast<jint>(g_sampleRate)
    };
    jintArray arr = env->NewIntArray(4);
    env->SetIntArrayRegion(arr, 0, 4, out);
    return arr;
}

JNIEXPORT jboolean JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeCopyVideoFrame(
    JNIEnv* env, jobject, jobject directByteBuffer
) {
    void* dst = env->GetDirectBufferAddress(directByteBuffer);
    jlong cap = env->GetDirectBufferCapacity(directByteBuffer);
    if (!dst || cap <= 0) return JNI_FALSE;
    std::lock_guard<std::mutex> lock(g_videoMutex);
    if (g_videoRGBA.empty() || static_cast<jlong>(g_videoRGBA.size()) > cap) return JNI_FALSE;
    std::memcpy(dst, g_videoRGBA.data(), g_videoRGBA.size());
    return JNI_TRUE;
}

JNIEXPORT jint JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeDrainAudio(
    JNIEnv* env, jobject, jshortArray outArray
) {
    jsize cap = env->GetArrayLength(outArray);
    std::vector<int16_t> chunk;
    {
        std::lock_guard<std::mutex> lock(g_audioMutex);
        if (g_audioQueue.empty()) return 0;
        size_t n = std::min(static_cast<size_t>(cap), g_audioQueue.size());
        chunk.assign(g_audioQueue.begin(), g_audioQueue.begin() + n);
        g_audioQueue.erase(g_audioQueue.begin(), g_audioQueue.begin() + n);
    }
    env->SetShortArrayRegion(outArray, 0, static_cast<jsize>(chunk.size()), chunk.data());
    return static_cast<jint>(chunk.size());
}

JNIEXPORT void JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeSetPointer(
    JNIEnv*, jobject, jfloat normX, jfloat normY, jboolean pressed
) {
    std::lock_guard<std::mutex> lock(g_inputMutex);
    float cx = std::max(-1.0f, std::min(1.0f, normX * 2.0f - 1.0f));
    float cy = std::max(-1.0f, std::min(1.0f, normY * 2.0f - 1.0f));
    g_pointerX = static_cast<int16_t>(cx * 32767.0f);
    g_pointerY = static_cast<int16_t>(cy * 32767.0f);
    g_pointerPressed = (pressed == JNI_TRUE);
}

JNIEXPORT void JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeSetMouse(
    JNIEnv*, jobject, jfloat dx, jfloat dy, jboolean left, jboolean right, jboolean middle
) {
    std::lock_guard<std::mutex> lock(g_inputMutex);
    g_mouseDeltaX += dx;
    g_mouseDeltaY += dy;
    g_mouseLeft = (left == JNI_TRUE);
    g_mouseRight = (right == JNI_TRUE);
    g_mouseMiddle = (middle == JNI_TRUE);
}

JNIEXPORT void JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeSetJoypadButton(
    JNIEnv*, jobject, jint buttonId, jboolean pressed
) {
    if (buttonId < 0 || buttonId >= 16) return;
    std::lock_guard<std::mutex> lock(g_inputMutex);
    if (pressed == JNI_TRUE) g_joypadMask |= (1U << buttonId);
    else g_joypadMask &= ~(1U << buttonId);
}

JNIEXPORT void JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeSendKey(
    JNIEnv*, jobject, jint retroKeycode, jint unicodeChar, jboolean down
) {
    std::lock_guard<std::mutex> lock(g_inputMutex);
    unsigned k = static_cast<unsigned>(retroKeycode);
    g_keyStates[k] = (down == JNI_TRUE);
    g_pendingKeys.push_back(PendingKeyEvent{
        down == JNI_TRUE,
        k,
        static_cast<uint32_t>(unicodeChar),
        0
    });
}

JNIEXPORT jboolean JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeSaveState(
    JNIEnv* env, jobject, jstring filePath
) {
    std::lock_guard<std::mutex> lock(g_coreMutex);
    if (!g_gameLoaded) return JNI_FALSE;
    size_t sz = g_core.retro_serialize_size();
    if (sz == 0) return JNI_FALSE;
    std::vector<uint8_t> buf(sz);
    if (!g_core.retro_serialize(buf.data(), sz)) return JNI_FALSE;

    const char* cPath = env->GetStringUTFChars(filePath, nullptr);
    FILE* f = fopen(cPath, "wb");
    env->ReleaseStringUTFChars(filePath, cPath);
    if (!f) return JNI_FALSE;
    size_t written = fwrite(buf.data(), 1, sz, f);
    fclose(f);
    return (written == sz) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeLoadState(
    JNIEnv* env, jobject, jstring filePath
) {
    std::lock_guard<std::mutex> lock(g_coreMutex);
    if (!g_gameLoaded) return JNI_FALSE;
    const char* cPath = env->GetStringUTFChars(filePath, nullptr);
    FILE* f = fopen(cPath, "rb");
    env->ReleaseStringUTFChars(filePath, cPath);
    if (!f) return JNI_FALSE;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (sz <= 0) { fclose(f); return JNI_FALSE; }
    std::vector<uint8_t> buf(static_cast<size_t>(sz));
    size_t rd = fread(buf.data(), 1, buf.size(), f);
    fclose(f);
    if (rd != buf.size()) return JNI_FALSE;
    return g_core.retro_unserialize(buf.data(), buf.size()) ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jstring JNICALL
Java_fr_stephan_mdosbox_core_EngineBridge_nativeGetLogs(JNIEnv* env, jobject) {
    std::lock_guard<std::mutex> lock(g_logMutex);
    std::string out;
    for (const auto& l : g_logs) {
        out += l;
        out += '\n';
    }
    return env->NewStringUTF(out.c_str());
}

} // extern "C"
