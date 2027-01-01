extends RefCounted
## Fields shared by the original opening map and list for a newly founded realm.

const Estimates = preload("res://core/sim/force_estimates.gd")


static func values(entry: Dictionary) -> Dictionary:
	var seat: GameState.City = entry["seat"]
	var world: GameState = entry["world"]
	var period := Estimates.remaining_days(world, false)
	var harvest_days := Estimates.remaining_days(world, true)
	var quarterly := DevelopmentRules.projected_yield(world, seat, DevelopmentRules.COMMERCE)
	var annual := DevelopmentRules.projected_yield(world, seat, DevelopmentRules.AGRICULTURE)
	var funds := 3000 + quarterly * 2
	var food := 30000 + annual * 2
	var projected_funds := quarterly * period / 90
	var projected_food := annual * harvest_days / 360
	var upkeep := Estimates.daily_food(Vector2i(0, seat.soldiers + seat.secondary_soldiers)) * harvest_days
	var population := seat.population + seat.military_population
	var reputation := 100 + population * maxi(seat.order - 300, 0) / 1000 / 5000
	if world.emperor_city == seat.id:
		reputation += 100
	var numbers := {
		12: reputation, 15: funds, 16: projected_funds, 17: food, 18: projected_food - upkeep,
		23: population, 24: seat.military_population, 25: seat.soldiers, 26: seat.secondary_soldiers,
		136: 1, 137: 1, 138: 1, 161: 0, 163: projected_funds, 165: funds + projected_funds,
		169: upkeep, 171: projected_food, 173: food + projected_food - upkeep, 177: 1,
	}
	var output := {2: entry["name"], 130: "817c".hex_decode(), 134: "817c".hex_decode()}
	for key: int in numbers:
		output[key] = str(numbers[key]).to_ascii_buffer()
	return output
