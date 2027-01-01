class_name San9Calc
extends RefCounted
## Exact integer/RNG primitives recovered from the supplied active SanCalc.dll.
## Source SHA256 and instruction ranges: docs/san-calc-evidence.md.
## Keeps x86 width, truncation and the supplied DLL's patched square root.
const U32_MASK: int = 0xffffffff
const U16_MASK: int = 0xffff
var random_state: int = 1

static func u32(value: int) -> int:
	return value & U32_MASK

static func i32(value: int) -> int:
	var bits = value & U32_MASK
	return bits - 0x100000000 if bits >= 0x80000000 else bits

static func u16(value: int) -> int:
	return value & U16_MASK

static func i16(value: int) -> int:
	var bits = value & U16_MASK
	return bits - 0x10000 if bits >= 0x8000 else bits

static func mul_low32(a: int, b: int) -> int:
	# Use 16-bit pieces so unsigned32 multiplication never needs unsigned64.
	return ((a & U16_MASK)*(b & U16_MASK) + (((a >> 16)*(b & U16_MASK) + (b >> 16)*(a & U16_MASK)) << 16)) & U32_MASK

static func muldiv_i32(a: int, b: int, divisor: int) -> int:
	if i32(divisor) == 0: return 0x7fff
	return i32(mul_low32(a,b)) / i32(divisor)

static func muldiv_u16(a: int, b: int, divisor: int) -> int:
	if u16(divisor) == 0: return 0x7fff
	return u16((u16(a)*u16(b)) / u16(divisor))

static func muldiv_u32(a: int, b: int, divisor: int) -> int:
	if u32(divisor) == 0: return 0x7fff
	# The original unsigned-long export explicitly MOVZX EAX,AX after DIV.
	return u16(mul_low32(a,b) / u32(divisor))

static func rmul_i32(a: int, percent: int) -> int:
	return muldiv_i32(a,percent,100)

static func rmul_u16(a: int, percent: int) -> int:
	return muldiv_u16(a,percent,100)

static func rmul_u32(a: int, percent: int) -> int:
	return muldiv_u32(a,percent,100)

static func limadd_i32(a: int, b: int, limit: int) -> int:
	return mini(i32(a+b),i32(limit))

static func limadd_i16(a: int, b: int, limit: int) -> int:
	return i16(mini(i16(a)+i16(b),i16(limit)))

static func limadd_u16(a: int, b: int, limit: int) -> int:
	return u16(mini(u16(a)+u16(b),u16(limit)))

static func limadd_u32(a: int, b: int, limit: int) -> int:
	return mini(u32(a+b),u32(limit))

static func limsub_i32(a: int, b: int) -> int:
	return maxi(i32(a-b),0)

static func limsub_i16(a: int, b: int) -> int:
	return maxi(i16(a-b),0)

static func limsub_u16(a: int, b: int) -> int:
	return maxi(u16(a)-u16(b),0)

static func limsub_u32(a: int, b: int) -> int:
	return maxi(u32(a)-u32(b),0)

static func min_i32(a: int, b: int) -> int: return mini(i32(a),i32(b))
static func min_i16(a: int, b: int) -> int: return mini(i16(a),i16(b))
static func min_u16(a: int, b: int) -> int: return mini(u16(a),u16(b))
static func min_u32(a: int, b: int) -> int: return mini(u32(a),u32(b))
static func max_i32(a: int, b: int) -> int: return maxi(i32(a),i32(b))
static func max_i16(a: int, b: int) -> int: return maxi(i16(a),i16(b))
static func max_u16(a: int, b: int) -> int: return maxi(u16(a),u16(b))
static func max_u32(a: int, b: int) -> int: return maxi(u32(a),u32(b))

static func minmax_i32(value: int, lower: int, upper: int) -> int:
	return mini(maxi(i32(value),i32(lower)),i32(upper))

static func minmax_i16(value: int, lower: int, upper: int) -> int:
	return mini(maxi(i16(value),i16(lower)),i16(upper))

static func minmax_u16(value: int, lower: int, upper: int) -> int:
	return mini(maxi(u16(value),u16(lower)),u16(upper))

static func minmax_u32(value: int, lower: int, upper: int) -> int:
	return mini(maxi(u32(value),u32(lower)),u32(upper))

static func kajuu(a: int, weight_a: int, b: int, weight_b: int) -> int:
	var divisor = i32(weight_a+weight_b)
	if divisor == 0: return 0
	return i32(mul_low32(a,weight_a)+mul_low32(b,weight_b)) / divisor

static func sqr(value: int) -> int:
	# Active DLL 0x10001180: FILD, FSQRT, FISTP. Default x87 round-nearest.
	if i32(value) < 0: return -0x80000000
	return int(floor(sqrt(float(i32(value)))+0.5))

static func figures(value: int) -> int:
	var remainder = i32(value) / 10
	var digits = 1
	while remainder != 0:
		digits += 1
		remainder = remainder / 10
	return digits

static func rate(a: int, b: int) -> int:
	var total = i32(a+b)
	if total == 0 or i32(a) == i32(b): return 50
	return mini(maxi(i32(mul_low32(a,100)) / total,1),100)

static func calc_nisa(a: int, b: int) -> int:
	return i32(maxi(i32(a),i32(b))-mini(i32(a),i32(b)))

static func get_bit_u16(value: int, mask: int) -> int:
	var bits = u16(mask)
	var low = bits & -bits
	return 0 if low == 0 else (u16(value)&bits) / low

static func get_bit_u32(value: int, mask: int) -> int:
	var bits = u32(mask)
	var low = bits & -bits
	return 0 if low == 0 else i32((u32(value)&bits) / low)

static func set_bit_u16(value: int, mask: int, field_value: int) -> int:
	var bits = u16(mask)
	var bounded = mini(get_bit_u16(bits,bits),maxi(i32(field_value),0))
	return u16((value & ~bits) | ((bits & -bits)*bounded))

static func set_bit_u32(value: int, mask: int, field_value: int) -> int:
	var bits = u32(mask)
	var bounded = mini(get_bit_u32(bits,bits),maxi(i32(field_value),0))
	return u32((value & ~bits) | mul_low32(bits & -bits,bounded))

static func next_state(state: int) -> int:
	return u32(mul_low32(state,0x41c64e6d)+0x3039)

func game_srand(seed_value: int) -> void:
	random_state = u32(seed_value)

func game_grand() -> int:
	return i32(random_state)

func game_rand() -> int:
	random_state = next_state(random_state)
	return (random_state >> 16) & 0x7fff

func rnd(upper_bound: int, kind: int, salt: int) -> int:
	var previous = random_state
	if kind != 11: random_state = next_state(maxi(i32(salt),1))
	var result = 0
	if i32(upper_bound) >= 2: result = game_rand() % i32(upper_bound)
	if kind != 11: random_state = previous
	return result

func kakuritsu(chance: int, kind: int, salt: int) -> int:
	return int(rnd(100,kind,salt) < i32(chance))

static func ai_preparation_share_original(person_count: int,total_population_military: int,total_secondary: int,total_soldiers: int,building_e0: int,building_soldiers: int,building_secondary: int,minimum: int) -> int:
	var denominator: int = maxi(1,i32(i32(total_population_military / 2 + total_secondary) + total_soldiers))
	# Facility E0 remains -1; integer division truncates its half to zero.
	var weight: int = i32(i32(building_e0 / 2 + building_soldiers) + building_secondary)
	var product: int = i32(mul_low32(weight,person_count))
	return maxi(minimum,product / denominator)

static func ai_preparation_budget_original(category: int,classified: bool) -> int:
	if not classified:
		return 0
	match category:
		0:
			return 40000
		1:
			return 3000
		2:
			return 30000
		3:
			return 10000
		5, 6:
			return 15000
	return 0

static func ai_preparation_packed_original(old_raw: int,persons: int,budget: int) -> int:
	var raw: int = set_bit_u32(old_raw,0xff,persons)
	budget = min_i32(budget,150000)
	var units: int = i32(budget + 2499) / 2500
	raw = set_bit_u32(raw,0x3f00,units)
	return i32(raw)

static func ai_commerce_gain_original(commerce: int,maximum: int,person_count: int,politics_sum: int) -> int:
	var remaining: int=i32(maximum-commerce)
	var root: int=sqr(mul_low32(remaining,4))
	var scaled: int=i32(mul_low32(root,i32(21-person_count)))
	scaled=i32(mul_low32(scaled,5))/100
	scaled=i32(mul_low32(scaled,politics_sum))/1000
	scaled=i32(mul_low32(scaled,3))
	return min_i32(remaining,i32(scaled+person_count))

static func ai_repair_gain_original(current: int,maximum: int,funds: int,person_count: int,intelligence_sum: int) -> int:
	var remaining: int=i32(maximum-current)
	var cap: int=min_i32(remaining,funds)
	var root: int=sqr(mul_low32(remaining,4))
	var scaled: int=i32(mul_low32(root,i32(21-person_count)))
	scaled=i32(mul_low32(scaled,5))/100
	scaled=i32(mul_low32(scaled,intelligence_sum))/1000
	return min_i32(cap,i32(person_count+i32(mul_low32(scaled,3))))

static func nonlinear_stat_original(value: int) -> int:
	var x: int=i32(value)
	var high: int=i32(3*maxi(i32(x-90),0))
	var upper: int=maxi(i32(high+2*min_i32(x,90)-160),0)
	var middle: int=maxi(i32(min_i32(x,80)-60),0)
	var half: int=min_i32(x,60)/2
	return i32(i32(upper+middle)+maxi(half,1))
