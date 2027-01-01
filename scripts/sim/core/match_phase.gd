extends RefCounted
## Explicit match phase state machine and mode configuration shared by
## client, host, and dedicated authority server.

enum Phase {
	LOBBY = 0,
	COUNTDOWN = 1,
	FIGHT = 2,
	SWEEP_REPLAY = 3,
	AUGMENT_DRAFT = 4,
	VICTORY = 5,
	VOTE = 6,
}

enum Mode {
	CLASSIC = 0,
	HEXTECH = 1,
}


class Ruleset:
	var mode: int = Mode.CLASSIC
	var target_score: int = 5
	var match_duration: float = 120.0
	var augments_enabled: bool = false
	var draft_choices: int = 3
	var draft_seconds: float = 18.0
	var max_rerolls: int = 1
	var max_augments: int = 4
	var sweep_enabled: bool = true
	var victory_replay_enabled: bool = true
	var round_index: int = 0
	var round_total: int = 1

	static func classic() -> Ruleset:
		return Ruleset.new()

	static func hextech() -> Ruleset:
		var r := Ruleset.new()
		r.mode = Mode.HEXTECH
		r.augments_enabled = true
		r.max_rerolls = 1
		r.max_augments = 3
		return r

	static func hextech_round(round_num: int) -> Ruleset:
		var r := Ruleset.new()
		r.mode = Mode.HEXTECH
		r.augments_enabled = true
		r.draft_choices = 3
		r.draft_seconds = 18.0
		r.max_rerolls = 0
		r.max_augments = 3
		r.round_index = clampi(round_num, 1, 3)
		r.round_total = 3
		if r.round_index < 3:
			r.target_score = 3
			r.match_duration = 60.0
			r.sweep_enabled = false
			r.victory_replay_enabled = false
		else:
			r.target_score = 5
			r.match_duration = 120.0
			r.sweep_enabled = true
			r.victory_replay_enabled = true
		return r

	func duplicate_ruleset() -> Ruleset:
		var copy := Ruleset.new()
		copy.mode = mode
		copy.target_score = target_score
		copy.match_duration = match_duration
		copy.augments_enabled = augments_enabled
		copy.draft_choices = draft_choices
		copy.draft_seconds = draft_seconds
		copy.max_rerolls = max_rerolls
		copy.max_augments = max_augments
		copy.sweep_enabled = sweep_enabled
		copy.victory_replay_enabled = victory_replay_enabled
		copy.round_index = round_index
		copy.round_total = round_total
		return copy
