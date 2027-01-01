class_name San9ForceEstimates
extends RefCounted
## Original43D9D0(90)/43F000(360) net-income getters. Uses actual live
## City fields and military/person lists; no economy simulation or balancing.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const SupplySelection=preload("res://scripts/original/daily_supply_selection.gd")


static func city_income(city: Dictionary,period: int,food: bool) -> int:
	#Cityv+100=43A5C0/v+104=43A640. Active SanCalc.sqr is the
	#source's patched x87-rounded square root, not an idealized formula.
	var population:=Calc.i32(int(city["population_civilian"])+int(city["population_military"]))
	var development: int=city["native_field_1d0" if food else "native_field_1cc"]
	var rate: int=Calc.i32(Calc.i32(Calc.sqr(population)+(300 if food else 600))*development)
	if not food:rate=Calc.i32(rate*6)
	rate=int(rate/(10 if food else 1000))
	rate=Calc.i32(rate*Calc.i32((4000 if food else 2500)-development))
	rate=int(rate/(4000 if food else 2500))
	return Calc.muldiv_i32(rate,period,360 if food else 90)


static func funds_cost(world,force_index: int,period: int) -> int:
	#43D920/4744B0 select all1100 militaries by exact raw owner.
	#4747F0→462DA0→460E30 copies each main-person list.471B10→
	#44D6D0 gives ruler status0 wage0, valid77-rank+30, otherwise1.
	var total:=0
	for military: Dictionary in world.militaries:
		if not Membership.military_valid(military) or int(military["owner_force_index"])!=force_index:continue
		var wages:=0
		for reference: int in military["members_main"]:
			var person: Dictionary=world.persons[reference]
			if int(person["status_code"])==0:continue
			var rank: int=person["official_rank_index"]
			wages=Calc.i32(wages+(int(world.definitions.ranks[rank]["native_field_30"]) if rank>=0 and rank<77 else 1))
		total=Calc.i32(total+Calc.muldiv_i32(wages,period,10))
	return total


static func food_cost(world,force_index: int,period: int) -> Dictionary:
	#43EDE0 uses two separate source filtered lists, not their daily union.
	#The original predicates/order are shared with50C7E0; only their true
	#combat/built memberships are reused, not period1's rounded requirement.
	var selected: Dictionary=SupplySelection.new().select_food_targets(world,force_index)
	if selected["error"]!=OK:return {"resolved":false,"error":selected["error"],"required_native_field":selected.get("field","")}
	var sums: Array[int]=[0,0]
	for ordinal in 2:
		for index: int in selected["combat" if ordinal==0 else "built"]:
			var military: Dictionary=world.militaries[index]
			sums[ordinal]=Calc.i32(sums[ordinal]+Calc.i32(int(military["soldiers"])+int(military["secondary_count_raw"]))) #4745A0.
	if Calc.i32(sums[0]+sums[1])<1:return {"resolved":true,"value":0}
	var combat:=Calc.muldiv_i32(Calc.i32(sums[0]+333),3,1000)
	var built:=int(Calc.i32(sums[1]+499)/500)
	return {"resolved":true,"value":Calc.i32(Calc.i32(combat+built)*period)}


static func net(world,force_index: int,food: bool) -> Dictionary:
	var period:=360 if food else 90
	var amount:=0
	#43D900/43DA80 iterate Force+78 actual ordered City list.
	for reference: int in world.forces[force_index]["members_city"]:
		amount=Calc.i32(amount+city_income(world.source_objects[reference],period,food))
	if food:
		var cost:=food_cost(world,force_index,period)
		if not cost["resolved"]:return cost
		amount=Calc.i32(amount-int(cost["value"]))
	else:amount=Calc.i32(amount-funds_cost(world,force_index,period))
	return {"resolved":true,"value":amount}


static func remaining_period(world,food: bool) -> int:
	#454B30 calls46A600/610 on the live Clock, then the actual signed
	#SanCalc.limsub import5FF314.454B90 adds seasons, not a fixed360.
	var date: Dictionary=world.calendar.date()
	var month: int=date["month"]
	var day: int=date["day"]
	var month_offset:=Calc.limsub_i32(month,1)
	var quarters:=Calc.limsub_i32(3,month_offset%3+1)
	var period: int=(quarters*3+Calc.limsub_i32(3,int(day/10)))*10
	if food:
		#46AA50 returns signed(month−1)/3. Preserve the source split
		#at season1, which makes its annual supply horizon asymmetric.
		var season: int=int((month-1)/3)
		period+=(Calc.limsub_i32(1,season) if season<2 else 5-season)*90
	return period


static func page_estimate(world,force_index: int,column: int) -> Dictionary:
	#Original per-Force43D9B0/43EDA0/43EFA0/43EFC0; aggregate callers
	#4430A0/050/0E0/200/1B0/240 retain their own source ruler filter.
	var food: bool=column in [169,171,173]
	var period:=360 if food else 90
	var income:=0
	for reference: int in world.forces[force_index]["members_city"]:
		income=Calc.i32(income+city_income(world.source_objects[reference],period,food))
	if column in [163,171]:return {"resolved":true,"value":income}
	var remaining:=remaining_period(world,food)
	var cost: Dictionary=food_cost(world,force_index,remaining) if food else {"resolved":true,"value":funds_cost(world,force_index,remaining)}
	if not cost["resolved"]:return cost
	if column in [161,169]:return cost
	var current: int=world.forces[force_index]["food" if food else "funds"]
	var predicted:=Calc.i32(Calc.i32(current+income)-int(cost["value"]))
	return {"resolved":true,"value":mini(1000000,maxi(income,predicted))}


static func city_population_growth(world: RefCounted,city: Dictionary,requested_order: int) -> int:
	#Original43B2D0 reads the global50 City/200 Facility/850 Military
	#lists without mutating World; this is a forecast getter, not the
	#daily settlement or a national simulation.
	var civilian: int=0
	var military: int=0
	var order_total: int=0
	for ordinal in 50:
		var city_ref: int=0x50000+ordinal
		if not world.source_object_valid(city_ref):continue
		var current: Dictionary=world.source_objects[city_ref]
		civilian=Calc.i32(civilian+int(current["population_civilian"]))
		military=Calc.i32(military+int(current["population_military"]))
		var current_unit: Dictionary=world.militaries[int(current["military_index"])]
		military=Calc.i32(military+int(current_unit["soldiers"]))
		military=Calc.i32(military+int(current_unit["secondary_count_raw"]))
		order_total=Calc.i32(order_total+int(current["native_field_1c4"]))
	for ordinal in 200:
		var facility_ref: int=0x40000+ordinal
		if not world.source_object_valid(facility_ref):continue
		var facility: Dictionary=world.source_objects[facility_ref]
		var embedded: Dictionary=world.militaries[int(facility["military_index"])]
		military=Calc.i32(military+int(embedded["soldiers"]))
		military=Calc.i32(military+int(embedded["secondary_count_raw"]))
	for ordinal in range(250,1100):
		var unit: Dictionary=world.militaries[ordinal]
		if not Membership.military_valid(unit):continue
		military=Calc.i32(military+int(unit["soldiers"]))
		military=Calc.i32(military+int(unit["secondary_count_raw"]))
	var amount: int=Calc.i32(Calc.i32(civilian-military)+99999)/100000
	amount=Calc.i32(amount*civilian)/1000
	amount=maxi(0,amount)
	var multiplier: int=requested_order
	if multiplier<0:multiplier=int(city["native_field_1c4"])
	return Calc.muldiv_i32(amount,multiplier,order_total)

