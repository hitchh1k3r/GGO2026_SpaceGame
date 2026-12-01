#+build !wasm32
#+build !wasm64p32

package game

import "core:os"
import "core:time"
import "core:time/datetime"
import "core:time/timezone"

PLATFORM :: Platform.Desktop

_read_entire_file :: proc(name: string, allocator := context.allocator, loc := #caller_location) -> (data: []byte, success: bool) {
	err: os.Error
	data, err = os.read_entire_file(name, allocator, loc)
	return data, err == nil
}

_write_entire_file :: proc(name: string, data: []byte, truncate := true) -> (success: bool) {
	return os.write_entire_file(name, data, truncate = truncate) == nil
}

_now :: proc() -> Time {
	now := time.now()
	dt, ok := time.time_to_datetime(now)
	if !ok {
		return { unix_seconds = i64(time.to_unix_seconds(now)) }
	}
	tz : ^datetime.TZ_Region
	tz, ok = timezone.region_load("local")
	if !ok {
		return { unix_seconds = i64(time.to_unix_seconds(now)) }
	}
	dt, ok = timezone.datetime_to_tz(dt, tz)
	if !ok {
		return { unix_seconds = i64(time.to_unix_seconds(now)) }
	}
	return {
		unix_seconds = i64(time.to_unix_seconds(now)),
		year         = int(dt.year),
		month        = int(dt.month),
		day          = int(dt.day),
		hour         = int(dt.hour),
		minute       = int(dt.minute),
		second       = int(dt.second),
		weekday      = int(time.weekday(now)),
	}
}
