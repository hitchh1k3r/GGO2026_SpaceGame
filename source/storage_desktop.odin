#+build !wasm32
#+build !wasm64p32

package game

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strings"

SAVE_DIR :: "saves"

// Turns a key into saves/<sanitized key>.sav so odd keys can't escape the folder.
@(private="file")
save_path :: proc(key: cstring) -> string {
  b := strings.builder_make(context.temp_allocator)
  strings.write_string(&b, SAVE_DIR)
  strings.write_byte(&b, '/')
  for c in string(key) {
    switch c {
    case 'a'..='z', 'A'..='Z', '0'..='9', '-', '_':
      strings.write_rune(&b, c)
    case:
      strings.write_byte(&b, '_')
    }
  }
  strings.write_string(&b, ".sav")
  return strings.to_string(b)
}

storage_save :: proc(key: cstring, data: rawptr, len: i32) {
  os.make_directory(SAVE_DIR)  // fine if it already exists
  bytes := mem.slice_ptr(cast(^u8)data, int(len))
  if err := os.write_entire_file(save_path(key), bytes); err != nil {
    fmt.eprintln("Could not write save file", err)
  }
}

// Returns stored length, or -1 if the key doesn't exist (same as the web version).
storage_load :: proc(key: cstring, out: rawptr, cap: i32) -> i32 {
  if data, err := os.read_entire_file(save_path(key), context.temp_allocator); err == nil {
    mem.copy(out, raw_data(data), min(len(data), int(cap)))
    return i32(len(data))
  } else {
    fmt.eprintln("Could not read save file", err)
  }
  return -1
}