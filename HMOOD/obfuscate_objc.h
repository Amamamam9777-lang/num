#ifndef ULTIMATE_OBFUSCATOR_H
#define ULTIMATE_OBFUSCATOR_H

/*
  C++14 compile-time string obfuscation with an Objective-C++ NSString adapter.

  Important:
  - This is string obfuscation, not encryption for secrets.
  - The string is decoded at runtime and can be recovered from process memory.
  - OBFUSCATE/OBF_NSSTRING keep a decoded per-thread buffer until it is wiped
    explicitly (or the thread exits). Do not treat this as secure secret storage.
  - Compile as C++14 or later.
*/

#include <cstddef>
#include <cstdint>
#include <string>

#if defined(__OBJC__)
#import <Foundation/Foundation.h>
#endif

namespace obf {

constexpr uint32_t hash_string(const char* str,
                               uint32_t h = 0x811C9DC5u) {
    return (*str == '\0')
        ? h
        : hash_string(str + 1,
                      (h ^ static_cast<uint8_t>(*str)) * 0x01000193u);
}

constexpr uint32_t lcg(uint32_t s) {
    return (1103515245u * s + 12345u) % 0x80000000u;
}

constexpr uint32_t multi_lcg(uint32_t s, int n) {
    return n == 0 ? s : multi_lcg(lcg(s), n - 1);
}

constexpr uint32_t xorshift(uint32_t x) {
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    return x;
}

template <std::size_t N, uint32_t K1, uint32_t K2, uint32_t SEED>
struct Obfuscator {
    char data[N]{};

    constexpr uint8_t key_byte(std::size_t i, uint32_t seed) const {
        const uint32_t s1 = multi_lcg(seed + static_cast<uint32_t>(i), 3);
        const uint32_t s2 = xorshift(s1 ^ K1);
        const uint32_t s3 = lcg(s2 ^ K2);
        return static_cast<uint8_t>(s1 ^ s2 ^ s3);
    }

    constexpr Obfuscator(const char* str) {
        uint32_t state = SEED;
        for (std::size_t i = 0; i < N; ++i) {
            uint8_t c = static_cast<uint8_t>(str[i]);
            c ^= static_cast<uint8_t>(K1);
            c ^= static_cast<uint8_t>(i * 0x5Au);
            c ^= key_byte(i, state);
            c ^= static_cast<uint8_t>((K2 >> ((i % 4) * 8)) & 0xFFu);
            data[i] = static_cast<char>(c);
            state = multi_lcg(state ^ static_cast<uint8_t>(str[i]), 2);
        }
    }
};

template <std::size_t N, uint32_t K1, uint32_t K2, uint32_t SEED>
class SmartString {
    mutable char decoded_[N]{};
    mutable bool decoded_flag_{false};
    const char* encrypted_;

    static uint32_t runtime_multi_lcg(uint32_t s, int n) {
        for (int i = 0; i < n; ++i) {
            s = (1103515245u * s + 12345u) % 0x80000000u;
        }
        return s;
    }

    static uint32_t runtime_xorshift(uint32_t x) {
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        return x;
    }

public:
    constexpr SmartString(const Obfuscator<N, K1, K2, SEED>& source)
        : encrypted_(source.data) {}

    SmartString(const SmartString&) = delete;
    SmartString& operator=(const SmartString&) = delete;

    void decrypt() const {
        if (decoded_flag_) return;

        uint32_t state = SEED;
        for (std::size_t i = 0; i < N; ++i) {
            uint8_t c = static_cast<uint8_t>(encrypted_[i]);

            c ^= static_cast<uint8_t>((K2 >> ((i % 4) * 8)) & 0xFFu);

            const uint32_t s1 =
                runtime_multi_lcg(state + static_cast<uint32_t>(i), 3);
            const uint32_t s2 = runtime_xorshift(s1 ^ K1);
            const uint32_t s3 = lcg(s2 ^ K2);

            c ^= static_cast<uint8_t>(s1 ^ s2 ^ s3);
            c ^= static_cast<uint8_t>(i * 0x5Au);
            c ^= static_cast<uint8_t>(K1);

            decoded_[i] = static_cast<char>(c);
            state = runtime_multi_lcg(
                state ^ static_cast<uint8_t>(c), 2);
        }

        decoded_flag_ = true;
    }

    // Wipes the decoded buffer. The next c_str() call decodes it again.
    void wipe() const {
        if (!decoded_flag_) return;
        volatile char* p = decoded_;
        for (std::size_t i = 0; i < N; ++i) p[i] = 0;
        decoded_flag_ = false;
    }

    ~SmartString() { wipe(); }

    const char* c_str() const {
        decrypt();
        return decoded_;
    }

    operator const char*() const { return c_str(); }

    operator std::string() const {
        decrypt();
        return std::string(decoded_);
    }

    std::size_t size() const { return N - 1; }
    bool is_decrypted() const { return decoded_flag_; }
};

} // namespace obf

#if defined(_MSC_VER)
#  define OBF_DETAIL_CAT_I(a, b) a##b
#  define OBF_DETAIL_CAT(a, b) OBF_DETAIL_CAT_I(a, b)
#  define OBF_DETAIL_LINE OBF_DETAIL_CAT(line_, __LINE__)
#else
#  define OBF_DETAIL_LINE __LINE__
#endif

/*
  The encrypted object MUST have static storage duration: SmartString keeps
  a pointer to its data. This fixes the dangling-pointer issue in the
  uploaded version, where the constexpr object was an automatic local.
*/
#define OBFUSCATE(str)                                                     \
    ([]() -> const char* {                                                 \
        constexpr std::size_t obf_n = sizeof(str);                         \
        static_assert((str)[obf_n - 1] == '\0',                             \
                      "OBFUSCATE requires a null-terminated literal");     \
        constexpr uint32_t obf_base =                                     \
            obf::hash_string(__FILE__) ^ obf::hash_string(__TIME__) ^     \
            static_cast<uint32_t>(OBF_DETAIL_LINE);                        \
        constexpr uint32_t obf_k1 = obf::xorshift(obf_base ^ 0xDEADBEEFu);\
        constexpr uint32_t obf_k2 = obf::multi_lcg(obf_base, 9);           \
        constexpr uint32_t obf_seed =                                     \
            obf::lcg(obf_k2 + static_cast<uint32_t>(OBF_DETAIL_LINE));     \
        static constexpr obf::Obfuscator<obf_n, obf_k1, obf_k2, obf_seed>  \
            obf_encrypted(str);                                            \
        thread_local static obf::SmartString<obf_n, obf_k1, obf_k2,        \
                                               obf_seed> obf_string(       \
                obf_encrypted);                                            \
        return obf_string.c_str();                                         \
    }())

#define OBF_KEY(str, key1, key2, seed)                                     \
    ([]() -> const char* {                                                 \
        constexpr std::size_t obf_n = sizeof(str);                         \
        static_assert((str)[obf_n - 1] == '\0',                             \
                      "OBF_KEY requires a null-terminated literal");       \
        static constexpr obf::Obfuscator<obf_n, key1, key2, seed>           \
            obf_encrypted(str);                                            \
        thread_local static obf::SmartString<obf_n, key1, key2, seed>      \
            obf_string(obf_encrypted);                                     \
        return obf_string.c_str();                                         \
    }())

#define OBF_STR(str) (std::string(OBFUSCATE(str)))

#if defined(__OBJC__)
/*
  Objective-C++ adapter. Use from .mm files, not pure Objective-C .m files.
  NSString copies the UTF-8 bytes, so it does not retain the char* pointer.
*/
#  define OBF_NSSTRING(str)                                                \
    ([NSString stringWithUTF8String:OBFUSCATE(str)])

// Compatibility alias used by Load.mm for UI strings.
#  define WOLF_UI_STRING(str) OBF_NSSTRING(str)
#endif

#endif // ULTIMATE_OBFUSCATOR_H
