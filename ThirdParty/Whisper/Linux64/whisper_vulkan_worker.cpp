#include "whisper.h"

#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>
#include <algorithm>

static std::string json_escape(const std::string & s) {
    std::ostringstream o;
    for (unsigned char c : s) {
        switch (c) {
            case '"':  o << "\\\""; break;
            case '\\': o << "\\\\"; break;
            case '\b': o << "\\b";  break;
            case '\f': o << "\\f";  break;
            case '\n': o << "\\n";  break;
            case '\r': o << "\\r";  break;
            case '\t': o << "\\t";  break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", c);
                    o << buf;
                } else {
                    o << c;
                }
        }
    }
    return o.str();
}

static std::string trim_str(const std::string & s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) start++;
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) end--;
    return s.substr(start, end - start);
}

static std::string match_spirit_box_command(const std::string & raw_text) {
    std::string lower;
    for (unsigned char c : raw_text) {
        if (std::isalnum(c) || std::isspace(c)) {
            lower.push_back(static_cast<char>(std::tolower(c)));
        }
    }
    if (lower.find("where are you") != std::string::npos) return "Where are you?";
    if (lower.find("who are you") != std::string::npos) return "Who are you?";
    if (lower.find("how old are you") != std::string::npos) return "How old are you?";
    if (lower.find("write in the book") != std::string::npos || lower.find("sign the book") != std::string::npos) return "Write in the book";
    if (lower.find("shift is over") != std::string::npos || lower.find("clock out") != std::string::npos) return "Your shift is over";
    if (lower.find("leave me alone") != std::string::npos || lower.find("go away") != std::string::npos) return "Leave me alone";
    if (lower.find("show yourself") != std::string::npos || lower.find("give us a sign") != std::string::npos) return "Show yourself";
    return "";
}

static bool load_wav_16k_mono(const std::string & path, std::vector<float> & pcmf32, float & out_rms, float & out_peak) {
    std::ifstream f(path, std::ios::binary);
    if (!f.is_open()) return false;

    f.seekg(0, std::ios::end);
    size_t file_size = static_cast<size_t>(f.tellg());
    if (file_size <= 44) return false;

    std::vector<uint8_t> buf(file_size);
    f.seekg(0, std::ios::beg);
    f.read(reinterpret_cast<char *>(buf.data()), file_size);

    // Locate 'data' chunk in WAV header
    size_t data_offset = 44;
    size_t data_bytes = file_size - 44;
    for (size_t i = 12; i + 8 <= file_size; ) {
        uint32_t chunk_size = 0;
        std::memcpy(&chunk_size, &buf[i + 4], 4);
        if (std::memcmp(&buf[i], "data", 4) == 0) {
            data_offset = i + 8;
            data_bytes = std::min<size_t>(chunk_size, file_size - data_offset);
            break;
        }
        i += 8 + chunk_size + (chunk_size & 1);
    }

    size_t n_samples = data_bytes / sizeof(int16_t);
    if (n_samples == 0) return false;

    pcmf32.resize(n_samples);
    const int16_t * s16 = reinterpret_cast<const int16_t *>(&buf[data_offset]);
    double sum_sq = 0.0;
    float peak = 0.0f;
    for (size_t i = 0; i < n_samples; ++i) {
        float v = static_cast<float>(s16[i]) / 32768.0f;
        pcmf32[i] = v;
        sum_sq += static_cast<double>(v) * static_cast<double>(v);
        float av = std::fabs(v);
        if (av > peak) peak = av;
    }
    out_rms = static_cast<float>(std::sqrt(sum_sq / static_cast<double>(n_samples)));
    out_peak = peak;
    return true;
}

static void quiet_log_cb(enum ggml_log_level level, const char * text, void * user_data) {
    (void)level;
    (void)user_data;
    // Keep stderr clean unless debugging
    fputs(text, stderr);
}

int main(int argc, char ** argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <model_path> [--cpu]\n", argv[0]);
        return 1;
    }
    std::string model_path = argv[1];
    bool use_gpu = true;
    for (int i = 2; i < argc; ++i) {
        if (std::string(argv[i]) == "--cpu") {
            use_gpu = false;
        }
    }

    whisper_log_set(quiet_log_cb, nullptr);

    auto t0 = std::chrono::steady_clock::now();
    whisper_context_params cparams = whisper_context_default_params();
    cparams.use_gpu = use_gpu;
    cparams.flash_attn = true;

    struct whisper_context * ctx = whisper_init_from_file_with_params(model_path.c_str(), cparams);
    if (!ctx) {
        printf("{\"event\":\"error\",\"message\":\"Failed to initialize whisper model\"}\n");
        fflush(stdout);
        return 2;
    }

    // Warm up Vulkan compute pipelines at startup so the first user utterance decodes in ~150 ms
    if (use_gpu) {
        std::vector<float> warmup_pcm(WHISPER_SAMPLE_RATE + 1600, 0.0f);
        whisper_full_params wparams = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        wparams.print_progress   = false;
        wparams.print_special    = false;
        wparams.print_realtime   = false;
        wparams.print_timestamps = false;
        wparams.single_segment   = true;
        wparams.no_context       = true;
        wparams.language         = "en";
        wparams.n_threads        = 4;
        wparams.greedy.best_of   = 1;
        whisper_full(ctx, wparams, warmup_pcm.data(), static_cast<int>(warmup_pcm.size()));
    }

    auto t1 = std::chrono::steady_clock::now();
    double load_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();

    std::string backend_name = use_gpu ? "Vulkan GPU (ggml-vulkan)" : "CPU (SIMD)";
    printf("{\"event\":\"ready\",\"backend\":\"%s\",\"use_gpu\":%s,\"load_ms\":%.1f,\"system_info\":\"%s\"}\n",
           json_escape(backend_name).c_str(),
           use_gpu ? "true" : "false",
           load_ms,
           json_escape(whisper_print_system_info()).c_str());
    fflush(stdout);

    std::string line;
    while (std::getline(std::cin, line)) {
        line = trim_str(line);
        if (line.empty()) continue;
        if (line == "QUIT" || line == "EXIT") break;

        std::vector<float> pcmf32;
        float rms = 0.0f;
        float peak = 0.0f;
        if (!load_wav_16k_mono(line, pcmf32, rms, peak)) {
            printf("{\"event\":\"error\",\"message\":\"Failed to read WAV file: %s\"}\n", json_escape(line).c_str());
            fflush(stdout);
            continue;
        }

        double audio_sec = static_cast<double>(pcmf32.size()) / static_cast<double>(WHISPER_SAMPLE_RATE);

        // Pad short utterances (< 1.05s) with silence to 1.1s so Whisper's Mel window is happy
        if (pcmf32.size() < WHISPER_SAMPLE_RATE + 1600) {
            pcmf32.resize(WHISPER_SAMPLE_RATE + 1600, 0.0f);
        }

        whisper_full_params wparams = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        wparams.print_progress   = false;
        wparams.print_special    = false;
        wparams.print_realtime   = false;
        wparams.print_timestamps = false;
        wparams.translate        = false;
        wparams.single_segment   = true;
        wparams.no_context       = true;
        wparams.language         = "en";
        wparams.n_threads        = 4;
        wparams. greedy.best_of  = 1;

        auto d0 = std::chrono::steady_clock::now();
        int ret = whisper_full(ctx, wparams, pcmf32.data(), static_cast<int>(pcmf32.size()));
        auto d1 = std::chrono::steady_clock::now();
        double decode_ms = std::chrono::duration<double, std::milli>(d1 - d0).count();

        if (ret != 0) {
            printf("{\"event\":\"error\",\"message\":\"whisper_full failed with code %d\"}\n", ret);
            fflush(stdout);
            continue;
        }

        std::string full_text;
        double prob_sum = 0.0;
        int token_count = 0;
        const int n_segments = whisper_full_n_segments(ctx);
        for (int i = 0; i < n_segments; ++i) {
            const char * seg_text = whisper_full_get_segment_text(ctx, i);
            if (seg_text) full_text += seg_text;
            const int n_tokens = whisper_full_n_tokens(ctx, i);
            for (int j = 0; j < n_tokens; ++j) {
                whisper_token_data td = whisper_full_get_token_data(ctx, i, j);
                prob_sum += td.p;
                token_count++;
            }
        }
        full_text = trim_str(full_text);
        double avg_prob = (token_count > 0) ? (prob_sum / token_count) : 0.0;
        std::string spirit_match = match_spirit_box_command(full_text);

        printf("{\"event\":\"result\",\"text\":\"%s\",\"decode_ms\":%.1f,\"audio_sec\":%.2f,\"confidence\":%.3f,\"rms\":%.4f,\"peak\":%.4f,\"spirit_box_match\":\"%s\",\"backend\":\"%s\"}\n",
               json_escape(full_text).c_str(),
               decode_ms,
               audio_sec,
               avg_prob,
               rms,
               peak,
               json_escape(spirit_match).c_str(),
               json_escape(backend_name).c_str());
        fflush(stdout);
    }

    whisper_free(ctx);
    return 0;
}
