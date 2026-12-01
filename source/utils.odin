// Wraps os.read_entire_file and os.write_entire_file, but they also work with emscripten.

package game

Time :: struct {
	unix_seconds: i64, // seconds since 1970-01-01 UTC
	year:         int,
	month:        int, // 1-12
	day:          int, // 1-31
	hour:         int, // 0-23
	minute:       int,
	second:       int,
	weekday:      int, // 0 = Sunday
}

Platform :: enum {
	Web,
	Desktop,
}

@(require_results)
read_entire_file :: proc(name: string, allocator := context.allocator, loc := #caller_location) -> (data: []byte, success: bool) {
	return _read_entire_file(name, allocator, loc)
}

write_entire_file :: proc(name: string, data: []byte, truncate := true) -> (success: bool) {
	return _write_entire_file(name, data, truncate)
}

@(require_results)
now :: proc() -> Time {
	return _now()
}
