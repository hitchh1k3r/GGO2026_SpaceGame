#+build wasm32, wasm64p32

package game

foreign import storage "env"

@(default_calling_convention="c")
foreign storage {
  storage_save :: proc(key: cstring, data: rawptr, len: i32) ---
  storage_load :: proc(key: cstring, out: rawptr, cap: i32) -> i32 ---
}
