extends RefCounted
## Hextech augment selection overlay hook for MatchPhase.Phase.AUGMENT_DRAFT.
## Uses only existing font-subset-safe UI strings plus card definitions from
## AugmentRegistry until the full Hextech design copy and font subset are added.

const Game = preload("res://scripts/sim/match.gd")
const AugmentDef = preload("res://scripts/sim/augments/augment_def.gd")
const AugmentRegistry = preload("res://scripts/sim/augments/augment_registry.gd")

const INK := Color("142b51")
const PAPER := Color("fcfeff")
const LEMON := Color("ffe054")
const AQUA := Color("62e9f9")
const NIGHT := Color("0e1940")
const ICE := Color("addefa")
const DIM := Color(0.026, 0.067, 0.19, 0.68)

const TIER_COLORS := [
	Color("b9d2ea"),
	Color("ffe054"),
	Color("d6a1ff"),
]


func draw_draft(ui, game: Game, slot: int) -> void:
	if slot < 0 or slot >= game.players.size():
		return
	var f: Game.Fighter = game.players[slot]
	if f.augments == null:
		return
	ui.hits.clear()
	ui.draw_rect(Rect2(Vector2.ZERO, Vector2(1440, 810)), DIM)
	var remaining := ceili(maxf(0.0, game.draft_left))
	ui.box(Vector2(720, 92), Vector2(220, 56), INK, 24, 3, LEMON)
	ui.text("%d 秒" % remaining, Vector2(720, 91), 30, LEMON, 0, INK, true)
	var offer: PackedInt32Array = f.augments.offer
	if f.augments.confirmed or offer.is_empty():
		ui.box(Vector2(720, 405), Vector2(460, 120), NIGHT, 28, 3, AQUA)
		ui.text("已准备", Vector2(720, 404), 34, AQUA, 0, INK, true)
		return
	var count := offer.size()
	var card_w := 340.0
	var card_h := 390.0
	var gap := 36.0
	var start_x := 720.0 - (count - 1) * (card_w + gap) * 0.5
	for i in count:
		var def := AugmentRegistry.get_def(offer[i])
		if def == null:
			continue
		var center := Vector2(start_x + i * (card_w + gap), 395.0)
		var tier_idx := clampi(def.tier, 0, TIER_COLORS.size() - 1)
		var accent: Color = TIER_COLORS[tier_idx]
		var key := "augment:pick:%d" % def.id
		ui.hits[key] = Rect2(center - Vector2(card_w, card_h) * 0.5, Vector2(card_w, card_h))
		var hot: bool = ui.hovered == key
		var shift := Vector2(0, 4 if ui.pressed == key else (-6 if hot else 0))
		ui.box(center + Vector2(0, 8), Vector2(card_w, card_h), Color(0, 0, 0, 0.35), 28)
		ui.box(center + shift, Vector2(card_w, card_h), NIGHT, 28, 4 if hot else 3, LEMON if hot else accent)
		ui.box(center + shift + Vector2(0, -142), Vector2(card_w - 44, 48), accent, 14)
		ui.fitted(def.title if def.title != "" else def.code, center + shift + Vector2(0, -142), card_w - 64, 24, INK, 0, true)
		ui.fitted(def.description, center + shift + Vector2(0, -10), card_w - 56, 20, PAPER)
		ui.button(key, center + shift + Vector2(0, 128), Vector2(210, 56), "选择", LEMON if hot else accent, 24)
	if f.augments.rerolls_left > 0:
		ui.button("augment:reroll", Vector2(720, 678), Vector2(220, 58), "随机  ×%d" % f.augments.rerolls_left, PAPER, 24)
