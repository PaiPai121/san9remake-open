class_name San9CalendarData
extends RefCounted
## Exact counter/calendar primitives; docs/commands-time-evidence.md.
## A complete execution day also runs native daily callbacks and phase tasks.
## This class implements the counter only, without inventing those operations.
const Calc = preload("res://scripts/original/san_calc.gd")
const SOURCE_SHA256 := "d20794aeff67301ec2bf8c3becb1e9944c68c6c0588fbfd4bf04e8597f0e5028"

var date_raw: int = 0
var scenario_start_date_raw: int = 0
var clock_field_5c_raw: int = 0 #46AB7E resets this signed tutorial-phase field.
var force_64_index: int = -1 #46AB85 NULL; independent of the current turn list.
var force_70_index: int = -1 #46AB8F NULL; original tutorial Force pointer.
var execution_flags_34_raw: int = 0 #46AB68 low WORD; separate phase flags.
var difficulty_raw: int = 0 #Clock+24;46AB30 resets,46A680 stores raw DWORD.
var mode_raw: int = 0 #Clock+28;46AB30 resets,46A690 stores raw DWORD.
var weather_raw: int = 1 #Legacy saved name: food-price conversion quote, NOT weather; Clock+1C.
var clock_field_18_raw: int = -1
var clock_field_20_raw: int = 0
var clock_field_2c_raw: int = 0
var option_flags_74_raw: int = 0x47 #46AB30→46A870 sets1/2/4/40.
var option_intensity_76_raw: int = 0 #Separate low-u16 value committed by561300.

func set_counter(current_date: int, initial_date: int) -> void:
	date_raw = Calc.i32(current_date)
	scenario_start_date_raw = Calc.i32(initial_date)
	clock_field_5c_raw = 0 #World's46ABC0/46AB30 reset precedes compact date loading.
	force_64_index = -1
	force_70_index = -1
	execution_flags_34_raw = 0
	difficulty_raw = 0
	mode_raw = 0
	weather_raw = 1
	clock_field_18_raw = -1
	clock_field_20_raw = 0
	clock_field_2c_raw = 0
	option_flags_74_raw = 0x47
	option_intensity_76_raw = 0

func set_difficulty(value: int) -> void:
	difficulty_raw = Calc.i32(value)

func set_mode(value: int) -> void:
	mode_raw = Calc.i32(value)

func set_weather(value: int) -> void:
	weather_raw = Calc.i32(value) #Legacy API name;46A660 writes the food quote used by4BEF30.

func set_option_flag(mask: int,enabled: bool) -> void:
	#46A870 changes only Clock+74's low word, independently of+76.
	option_flags_74_raw = ((option_flags_74_raw|mask) if enabled else (option_flags_74_raw&~mask))&65535

func set_option_intensity(value: int) -> void:
	option_intensity_76_raw = value&65535

func set_field_5c(value: int) -> void:
	clock_field_5c_raw = Calc.i32(value) #46A6D0 with the actual Clock receiver.

func increment_field_5c() -> void:
	clock_field_5c_raw = Calc.i32(clock_field_5c_raw + 1) #46A6E0.

static func decode_date(raw_date: int) -> Dictionary:
	# 46A580 /46A5A0 /46A5D0: signed x86 quotients truncate toward zero.
	var value := Calc.i32(raw_date)
	return {"year": 130 + value / 360, "month": 1 + (value / 30) % 12, "day": 1 + value % 30}

func date() -> Dictionary:
	return decode_date(date_raw)

func season() -> int:
	#46AA50: signed(month-1)/3.
	return int((int(date()["month"])-1)/3)

func elapsed_days() -> int:
	# 454B10 -> signed SanCalc.limsub(current,start).
	return Calc.limsub_i32(date_raw, scenario_start_date_raw)

func add_date_fields(days: int, months: int, years: int) -> void:
	# 452E50 ->46AAA0 calls years, months, days in that order.
	# 46A8A0 /46A8C0 /46A8E0 ignore nonpositive increments.
	var year_count := Calc.i32(years)
	var month_count := Calc.i32(months)
	var day_count := Calc.i32(days)
	if year_count > 0:
		date_raw = Calc.i32(date_raw + Calc.i32(year_count * 360))
	if month_count > 0:
		date_raw = Calc.i32(date_raw + Calc.i32(month_count * 30))
	if day_count > 0:
		date_raw = Calc.i32(date_raw + day_count)

func increment_daily_counter() -> bool:
	# Counter/result portion of50A340. Caller must run daily work, notably
	# 508930 ->52E050, even when the returned ten-day boundary flag is false.
	add_date_fields(1, 0, 0)
	return int(date()["day"]) % 10 == 1

static func inspect_save_head_prefix(raw: PackedByteArray) -> Dictionary:
	# 45AF50 writes /457530 reads this prefix. Remaining header bytes remain
	# authoritative and uninterpreted; this is not a full campaign-save reader.
	if raw.size() < 22:
		return {}
	return {"raw": raw, "version_raw": _u32(raw, 0), "scenario_version_raw": _u32(raw, 4),
		"current_date_raw": _u32(raw, 8), "current_date_signed": Calc.i32(_u32(raw, 8)),
		"scenario_start_date_raw": _u16(raw, 12), "leader_portrait_index_raw": _u16(raw, 14),
		"system_save_year_raw": _u16(raw, 16), "scenario_title_ordinal_raw": int(raw[18]),
		"scenario_state_raw": int(raw[19]), "clock_field_24_raw": int(raw[20]),
		"clock_field_28_raw": int(raw[21]), "unmapped_tail": raw.slice(22)}

static func _u16(raw: PackedByteArray, at: int) -> int:
	return int(raw[at]) | (int(raw[at + 1]) << 8)

static func _u32(raw: PackedByteArray, at: int) -> int:
	return _u16(raw, at) | (_u16(raw, at + 2) << 16)
