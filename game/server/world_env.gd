extends RefCounted
## The world clock and the weather. The server owns this state and sends a copy
## to every client. A client never sets it and never moves it.
##
## The clock starts at day 1, 6:40 and moves one game minute per real second.
## One game day takes 1440 real seconds, which is 24 real minutes.
##
## Weather changes only at the set hours 0, 6, 12 and 18. The seed and the
## step sequence belong to the server. Two clients on one world read the same
## state, so they see the same hour and the same sky.

const MINUTES_PER_DAY := 1440
const START_DAY := 1
## 6:40 on day 1, in minutes from midnight.
const START_MINUTE := 400
const MINUTES_PER_REAL_SECOND := 1.0
const WEATHER_STATES := ["clear", "cloud", "rain"]
## The hours when the weather can change, in server clock hours.
const WEATHER_HOURS := [0, 6, 12, 18]
## The server seed for the weather steps.
const WEATHER_SEED := 7

var day := START_DAY
var minute := START_MINUTE
var weather := ""
var weather_seed := WEATHER_SEED
var _total := START_MINUTE
var _carry := 0.0


func _init(seed_value := WEATHER_SEED) -> void:
	weather_seed = seed_value
	_sync_weather()


## Moves the clock by real seconds. Returns true when the day, the minute or the
## weather changed, so the server can broadcast the new state.
func advance(delta: float) -> bool:
	if delta <= 0.0:
		return false
	var before_day := day
	var before_minute := minute
	var before_weather := weather
	_carry += delta * MINUTES_PER_REAL_SECOND
	var whole := int(floor(_carry + 0.000000001))
	if whole > 0:
		_carry = maxf(0.0, _carry - float(whole))
		_total += whole
		day = START_DAY + _total / MINUTES_PER_DAY
		minute = _total % MINUTES_PER_DAY
		_sync_weather()
	return day != before_day or minute != before_minute or weather != before_weather


## Sets the clock to one exact game day and minute for a deterministic server
## or a headless test. Total minutes reset to that day at midnight.
func set_time(day_value: int, minute_value: int) -> void:
	var clean_day := maxi(1, day_value)
	var clean_minute := posmod(minute_value, MINUTES_PER_DAY)
	_total = (clean_day - START_DAY) * MINUTES_PER_DAY + clean_minute
	day = START_DAY + _total / MINUTES_PER_DAY
	minute = _total % MINUTES_PER_DAY
	_carry = 0.0
	_sync_weather()


## Sets the clock from total minutes from day 1, 00:00.
func set_total_minutes(total_minutes: int) -> void:
	var total := maxi(0, total_minutes)
	set_time(total / MINUTES_PER_DAY + START_DAY, total % MINUTES_PER_DAY)


## The current state as the server sends it to a client.
func state() -> Dictionary:
	return {"day": day, "minute": minute, "clock": clock_text(), "weather": weather}


## Minutes from day 1, 00:00. Other server systems use this to follow the clock.
func total_minutes() -> int:
	return _total


## The clock in plain words, for example "day 1, 6:40".
func clock_text() -> String:
	var hour_value := int(minute) / 60
	var minute_part := str(int(minute) % 60).pad_zeros(2)
	return "day " + str(day) + ", " + str(hour_value) + ":" + minute_part


## The weather at one minute of one day. The server seed and the step number
## pick the state, and every step differs from the one before it.
func weather_for(day_value: int, minute_value: int) -> String:
	var slot := weather_slot(minute_value)
	var step := (maxi(1, day_value) - 1) * WEATHER_HOURS.size() + slot
	var index: int = (weather_seed + step) % WEATHER_STATES.size()
	return String(WEATHER_STATES[index])


## The slot of the last set hour at or before this minute.
func weather_slot(minute_value: int) -> int:
	var slot := 0
	for index in WEATHER_HOURS.size():
		var start := int(WEATHER_HOURS[index]) * 60
		if minute_value >= start:
			slot = index
	return slot


## The weather steps of one day, in the order of WEATHER_HOURS.
func steps_for_day(day_value: int) -> Array:
	var out: Array = []
	for hour_value: int in WEATHER_HOURS:
		out.append(weather_for(day_value, hour_value * 60))
	return out


func _sync_weather() -> void:
	weather = weather_for(day, minute)
