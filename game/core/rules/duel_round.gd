extends RefCounted
## Resolve a mounted duel between already selected officers.

const Officers = preload("res://core/rules/battle_officers.gd")
const Health = preload("res://core/rules/officer_health.gd")

enum Outcome { GUARD, HIT, HEAVY_HIT, WOUND }
const MAX_STAMINA := 100
const MAX_BOUTS := 5


static func challenge_chance(front_rank: int, mounted_formation: bool) -> int:
	return front_rank * (6 if mounted_formation else 3)


static func challenge_limit(challenger: GameState.Person) -> int:
	return challenger.effective_strength + (2 - challenger.disposition) * 3


static func renewed_stamina(stamina: int) -> int:
	return mini(MAX_STAMINA, stamina + 20)


static func morale_result(stamina: Vector2i, available: Vector2i, entered: Vector2i) -> Vector2i:
	# The remaining right-side fighter takes precedence if the left side
	# falls at the end of a bout. Morale uses the original signed adjustment.
	var winner := 1 if stamina.y > 0 else 0
	var amount := 0
	if stamina[winner] > 0:
		amount = (stamina[winner] + mini(0, available[winner] - entered[winner] - 1) * 100) / 5 + 10
	return Vector2i(winner, amount)


static func fight(left: Array[GameState.Person], right: Array[GameState.Person], roll: Callable) -> Dictionary:
	var teams := [left, right]
	var entered := Vector2i.ZERO
	var stamina := Vector2i(MAX_STAMINA, MAX_STAMINA)
	var fighters: Array[GameState.Person] = [null, null]
	var bouts: Array[Dictionary] = []
	var defeated: Array[Vector2i] = []
	var continued: Array[int] = []
	for bout in MAX_BOUTS:
		for side in 2:
			if fighters[side] == null:
				if entered[side] >= teams[side].size():
					break
				fighters[side] = teams[side][entered[side]]
				entered[side] += 1
				stamina[side] = MAX_STAMINA
			else:
				stamina[side] = renewed_stamina(stamina[side])
				if fighters[side].id not in continued:
					continued.append(fighters[side].id)
		if fighters[0] == null or fighters[1] == null:
			break
		var blows: Array[Dictionary] = []
		var starting_stamina := stamina
		var strength := Vector2i(fighters[0].effective_strength, fighters[1].effective_strength)
		var health := Vector2i(fighters[0].health, fighters[1].health)
		while stamina.x > 0 and stamina.y > 0:
			var exchange_hits := exchange(fighters[0], fighters[1], stamina, roll)
			for hit: Dictionary in exchange_hits:
				stamina[1 - int(hit["attacking_side"])] = int(hit["stamina_after"])
			blows.append_array(exchange_hits)
		var loser := int(stamina.y == 0)
		bouts.append({"officers": Vector2i(fighters[0].id, fighters[1].id),
			"stamina": starting_stamina, "strength": strength, "health": health,
			"blows": blows, "losing_side": loser})
		defeated.append(Vector2i(loser, fighters[loser].id))
		fighters[loser] = null
	return {"bouts": bouts, "defeated": defeated, "continued": continued, "stamina": stamina, "entered": entered,
		"lineups": [left.map(func(person: GameState.Person) -> int: return person.id),
			right.map(func(person: GameState.Person) -> int: return person.id)]}


static func strike(attacker: GameState.Person, defender: GameState.Person, attacker_stamina: int,
		defender_stamina: int, roll: Callable) -> Dictionary:
	var advantage := attacker.effective_strength - defender.effective_strength
	var guard := mini(8, defender.disposition * 2 + 2 - advantage / 5)
	if defender.character_key in [3, 9] and advantage <= -20:
		guard = 40
	if int(roll.call(0, 99)) < guard:
		return {"outcome": Outcome.GUARD, "damage": 0}

	var score_gap := Officers.strength_score(attacker.effective_strength) - Officers.strength_score(defender.effective_strength)
	var ceiling := 33 if attacker.character_key == 3 and advantage >= 20 else 22
	var damage := clampi(score_gap / 3 + 20, 5, ceiling)
	damage += int(roll.call(0, (MAX_STAMINA - attacker_stamina) / 20 + 1))
	var boldness := 4 - attacker.disposition
	var wound := mini(8, advantage * 4 / 5 + boldness * 2)
	if int(roll.call(0, 99)) < wound:
		var injury := int(roll.call(0, 2 if advantage >= 0 else 1)) + 1
		Health.set_health(defender, mini(7, defender.health + injury))
		damage = damage * 3 + maxi(10, (defender_stamina - attacker_stamina) / 2)
		return {"outcome": Outcome.WOUND, "damage": damage}

	var heavy_ceiling := 24 if attacker.character_key == 4 and advantage >= 20 else 12
	var heavy := mini(heavy_ceiling, boldness * 3 + advantage / 5)
	if int(roll.call(0, 99)) < heavy:
		return {"outcome": Outcome.HEAVY_HIT, "damage": damage * 2}
	return {"outcome": Outcome.HIT, "damage": damage}


static func exchange(left: GameState.Person, right: GameState.Person, stamina: Vector2i, roll: Callable) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var fighters := [left, right]
	for side in 2:
		var other := 1 - side
		var hit := strike(fighters[side], fighters[other], stamina[side], stamina[other], roll)
		var spent := mini(stamina[other], int(hit["damage"]))
		hits.append({"attacking_side": side, "outcome": hit["outcome"], "stamina_lost": spent,
			"stamina_before": stamina[other], "stamina_after": stamina[other] - spent,
			"injury": fighters[other].health, "strength_after": fighters[other].effective_strength})
		stamina[other] -= spent
		if stamina[other] == 0:
			break
	return hits
