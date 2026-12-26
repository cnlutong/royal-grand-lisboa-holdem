extends "res://tests/table_layout.gd"

# Intercept the last signal before NetworkClient. Never send wagers from this fixture.
var sent := []
var notes := []
var checks := 0
var dock: ActionDockView
var s: Dictionary

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",label," submissions=",sent)

func show_quote(turn: int, price: int, actor: Variant) -> void:
	s.actingSeat = actor
	s.turnId = turn
	s.currentHighestBet = price
	s.minRaiseTo = price + 20
	s.totalPot = price + 60
	s.seats[0].betThisStreet = 0
	s.seats[1].betThisStreet = price
	s.seats[1].lastAction = {"type":"raise","amount":price,"handId":s.handNumber}
	table._on_snapshot_updated(s)

func prepare(chips := 500, price := 20, actor := 1) -> void:
	s.handNumber += 1
	s.street = "river"
	s.seats[0].chips = chips
	s.mySeatIndex = 0
	sent.clear()
	notes.clear()
	show_quote(5,price,actor)
	await get_tree().process_frame
	await get_tree().process_frame
