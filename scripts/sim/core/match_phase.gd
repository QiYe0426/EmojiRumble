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

	static func classic() -> Ruleset:
		return Ruleset.new()

	static func hextech() -> Ruleset:
		var r := Ruleset.new()
		r.mode = Mode.HEXTECH
		r.augments_enabled = true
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
		return copy
