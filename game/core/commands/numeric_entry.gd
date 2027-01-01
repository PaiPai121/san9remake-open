extends RefCounted
## Values and commands for the original numeric-entry window.

var minimum: int
var maximum: int
var value: int
var hold_count := 0
var hold_time := 0
var hold_interval := 0
var repeat_count := 0


func _init(low: int, high: int, initial: int) -> void:
	minimum = low
	maximum = high
	value = initial if initial >= low and initial <= high else high


func can_accept() -> bool:
	return value >= minimum and value <= maximum


func command(id: int) -> String:
	if id >= 1000 and id <= 1009:
		if value / 1000000 == 0:
			value = value * 10 + (id - 1000) * (-1 if value < 0 else 1)
	elif id == 1010:
		if value / 100000 == 0:
			value *= 100
		elif value / 1000000 == 0:
			value *= 10
	elif id == 1013:
		value = minimum
	elif id == 1014:
		value = maximum
	elif id == 1015:
		value /= 10
	elif id == 1016:
		value = 0
	elif id == 1017 and can_accept():
		return "accept"
	elif id in [1018, 1020]:
		return "cancel"
	elif id == 1019:
		return "help"
	return ""


func set_slider(offset: int, length: int = 120) -> void:
	value = minimum + (maximum - minimum) * clampi(offset, 0, length) / length


func slider_offset(length: int = 120) -> int:
	if maximum == minimum:
		return length
	return (clampi(value, minimum, maximum) - minimum) * length / (maximum - minimum)


func advance_hold(direction: int, now: int) -> bool:
	if direction == 0:
		hold_count = 0
		return false
	if hold_count != 0 and now - hold_time <= hold_interval:
		return false
	hold_time = now
	hold_interval = 336 if hold_count < 2 else 48
	var before := value
	var step := _step(hold_count, value)
	value = mini(maximum, value + step) if direction > 0 else maxi(minimum, value - step)
	hold_count = mini(hold_count + 1, 200)
	return value != before


func keyboard_step(direction: int, repeat: bool) -> void:
	repeat_count = mini(repeat_count + 1, 200) if repeat else 0
	var step := _step(repeat_count, value)
	value = mini(maximum, value + step) if direction > 0 else maxi(minimum, value - step)


static func _step(count: int, current: int) -> int:
	for pair: Array in [[180, 1000000], [150, 100000], [120, 10000], [90, 1000], [60, 100], [30, 10]]:
		if count >= int(pair[0]) and current % int(pair[1]) == 0:
			return int(pair[1])
	return 1
