#include <emscripten.h>

EM_JS(void, storage_save, (const char* key, const unsigned char* data, int len), {
    const bytes = HEAPU8.subarray(data, data + len);
    let s = "";
    for (let i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
    localStorage.setItem(UTF8ToString(key), btoa(s));
});

// returns stored length, or -1 if the key doesn't exist
EM_JS(int, storage_load, (const char* key, unsigned char* out, int cap), {
    const v = localStorage.getItem(UTF8ToString(key));
    if (v === null) return -1;
    const s = atob(v);
    const n = Math.min(s.length, cap);
    for (let i = 0; i < n; i++) HEAPU8[out + i] = s.charCodeAt(i);
    return s.length;
});
