extends RefCounted
## Single client-side visual registry for all playable heroes.
## Mirrors scripts/sim/heroes/hero_registry.gd without leaking rendering assets
## into scripts/sim/ or server/authority.gd. Adding a new hero's visuals only
## requires adding one entry in _build().

const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")


class HeroVisual:
	var id: int = 0
	var display_name: String = ""
	var color: Color = Color.WHITE
	var top_hex: String = "#ffffff"
	var bottom_hex: String = "#cccccc"
	var trail_color: Color = Color.WHITE
	var puff_hue: Color = Color.WHITE
	var sweep_title: String = ""
	var skill_sfx: String = "shock"
	var spotlight_hint: String = ""
	var spotlight_subhint: String = ""
	var expression_svg: String = ""
	var sticker_svg: String = ""


static var _visuals: Array[HeroVisual] = []


static func _make(
		id: int,
		display_name: String,
		color_hex: String,
		top_hex: String,
		bottom_hex: String,
		trail_hex: String,
		puff_hex: String,
		sweep_title: String,
		skill_sfx: String,
		spotlight_hint: String,
		spotlight_subhint: String,
		expression_svg: String,
		sticker_svg: String
	) -> HeroVisual:
	var v := HeroVisual.new()
	v.id = id
	v.display_name = display_name
	v.color = Color(color_hex)
	v.top_hex = top_hex
	v.bottom_hex = bottom_hex
	v.trail_color = Color(trail_hex)
	v.puff_hue = Color(puff_hex)
	v.sweep_title = sweep_title
	v.skill_sfx = skill_sfx
	v.spotlight_hint = spotlight_hint
	v.spotlight_subhint = spotlight_subhint
	v.expression_svg = expression_svg
	v.sticker_svg = sticker_svg
	return v


static func _ensure() -> void:
	if not _visuals.is_empty():
		return
	_visuals = [
		_make(
			0, "大笑", "#ffcb23", "#ffee58", "#ff9317", "ffb532", "ffbf72",
			"震撼全场", "shock",
			"震飞身边的对手", "撞到墙壁后晕眩 1 秒",
			"""
			<g fill="#ff8b36"><ellipse cx="45" cy="142" rx="24" ry="14"/><ellipse cx="211" cy="142" rx="24" ry="14"/></g>
			<path d="M54 73 Q78 86 98 109 Q70 109 47 121 M202 73 Q178 86 158 109 Q186 109 209 121"
			 fill="none" stroke="#391c24" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>
			<path d="M49 146 Q128 157 207 146 C210 181 178 227 128 227 C78 227 46 181 49 146" fill="#441828"/>
			<path d="M60 153 Q128 162 196 153 L191 166 Q128 178 65 166Z" fill="#fffdf3"/>
			<path d="M84 207 Q107 181 128 195 Q155 183 172 207 Q128 237 84 207" fill="#ff4663"/>
			""",
			"""<path d="M117 106 Q94 109 73 133 L111 119" fill="#ff8439" stroke-width="4"/>
			<path d="M132 61 L145 84 L171 88 L152 108 L155 135 L130 122 L105 132 L110 105 L92 84 L119 82Z" fill="#ff8734"/>
			<path d="M132 81 L138 94 L151 96 L141 105 L143 118 L130 111 L118 116 L121 103 L112 93 L125 93Z" stroke="none" fill="#fff39b"/>"""
		),
		_make(
			1, "小恶魔", "#aa5bf4", "#da9bff", "#7b32da", "ac65ff", "c495ff",
			"魔影吞噬", "vortex",
			HeroRegistry.get_hero(1).skill_hint, "隐身命中攒能量，满 5 点可放黑色龙卷风",
			"""
			<g fill="#2b103f">
			<ellipse cx="76" cy="113" rx="22" ry="25"/><ellipse cx="180" cy="113" rx="22" ry="25"/>
			<path d="M30 61 Q57 86 114 97 L111 115 Q46 107 30 61 M226 61 Q199 86 142 97 L145 115 Q210 107 226 61"/>
			<path d="M41 149 Q128 187 215 145 Q203 202 136 217 Q69 224 41 149"/>
			</g>
			<path fill="#fff5ff" d="M58 162 L87 170 L76 189Z M198 159 L169 169 L182 186Z"/>
			<path fill="#ff66a5" d="M102 207 Q118 191 132 199 Q153 187 161 201 Q139 216 102 207"/>
			<g fill="white"><circle cx="69" cy="111" r="6"/><circle cx="173" cy="111" r="6"/></g>
			""",
			"""<path d="M95 128 L116 106 L95 86 L94 68 L117 82 L110 86 L126 97 L138 81 L132 75 L158 63 L151 90 L145 88 L136 105 L149 114 L153 105 L168 128 L141 129 L125 116 L104 138Z" fill="#5c288a"/>"""
		),
		_make(
			2, "暴脾气", "#ff5540", "#ed2b27", "#ff9c35", "ff4b46", "ff927b",
			"烈焰重击", "rocket",
			HeroRegistry.get_hero(2).skill_hint, "流血 3 秒，5 秒内对同一流血者打满 100% 斩杀",
			"""
			<g fill="#361823">
			<ellipse cx="75" cy="119" rx="20" ry="25"/><ellipse cx="181" cy="119" rx="20" ry="25"/>
			<path d="M30 69 L110 99 L109 117 Q48 110 30 69 M226 69 L146 99 L147 117 Q208 110 226 69"/>
			</g>
			<path d="M76 199 Q128 148 180 199" fill="none" stroke="#381624" stroke-width="18" stroke-linecap="round"/>
			<path d="M147 42 Q160 42 160 29 M175 29 Q175 42 188 42 M188 56 Q175 56 175 69 M160 69 Q160 56 147 56"
			 fill="none" stroke="#ffedb3" stroke-width="8" stroke-linecap="round"/>
			""",
			"""<path d="M128 139 C104 139 82 116 105 86 L109 101 Q133 75 126 55 Q147 65 150 98 L160 86 Q181 130 128 139Z" fill="#ff9e19"/>
			<path d="M122 132 Q109 121 134 96 Q154 129 131 132Z" fill="#ffed69" stroke="none"/>"""
		),
		_make(
			3, "冰冰", "#48c7fa", "#b5f8ff", "#2777f8", "51eaff", "74ddff",
			"冰封领域", "chill",
			"点按前方 180° 减速 50%，持续 1 秒", "长按冻结 0.5～4 秒，每冻住一人可瞬移一次",
			"""
			<path d="M20 128 Q128 217 236 128 Q223 198 128 225 Q33 198 20 128" fill="#3677e6" opacity=".45"/>
			<path d="M42 87 Q68 87 90 59 M214 87 Q188 87 166 59"
			 fill="none" stroke="#183262" stroke-width="12" stroke-linecap="round"/>
			<g fill="#182553"><ellipse cx="78" cy="118" rx="19" ry="23"/><ellipse cx="178" cy="118" rx="19" ry="23"/></g>
			<g fill="#fff"><circle cx="71" cy="111" r="6"/><circle cx="171" cy="111" r="6"/></g>
			<path d="M65 197 Q48 183 63 163 Q80 151 128 151 Q176 151 193 163 Q208 183 191 197 Q128 210 65 197Z"
			 stroke="#192252" stroke-width="9" fill="#fff"/>
			<path d="M59 178 Q128 171 197 178 M90 159 V198 M128 154 V201 M166 159 V198"
			 fill="none" stroke="#6686cb" stroke-width="5"/>
			<path d="M64 202 L80 203 L77 222Z M87 205 L104 208 L97 239Z M156 207 L176 204 L162 235Z M54 40 L70 39 L71 56 L80 34 L95 30 L99 47 L107 27 L135 23 L152 33 L170 22 Q107 -4 54 40Z" fill="#d5ffff"/>
			""",
			"""<path d="M130 57 V141 M93 78 L167 120 M93 120 L167 78 M115 68 L130 81 L145 68 M115 130 L130 117 L145 130 M95 95 L111 88 L108 70 M95 103 L111 110 L108 128 M165 95 L149 88 L152 70 M165 103 L149 110 L152 128" fill="none" stroke-width="9" stroke-linecap="round"/>
			<path d="M130 85 L143 92 V106 L130 113 L117 106 V92Z" fill="#198fff"/>"""
		),
		_make(
			4, "晕乎乎", "#95db39", "#cefa54", "#3fbb52", "90e440", "b1ed64",
			"毒雾弥漫", "bubble",
			"地面释放半球毒雾，空中释放球形毒雾", "",
			"""
			<path d="M33 90 Q65 89 92 68 M223 90 Q191 89 164 68" stroke="#306236" stroke-width="11" stroke-linecap="round" fill="none"/>
			<path d="M44 100 Q74 129 105 100 Q105 136 74 136 Q44 136 44 100 M151 100 Q182 129 212 100 Q212 136 182 136 Q151 136 151 100" fill="#223623"/>
			<g fill="#52ba56"><ellipse cx="54" cy="162" rx="27" ry="20"/><ellipse cx="202" cy="162" rx="27" ry="20"/></g>
			<path d="M51 141 Q78 150 72 175 M205 141 Q178 150 184 175" stroke="#478d37" stroke-width="7" stroke-linecap="round" fill="none"/>
			<path d="M83 179 C102 151 108 200 128 173 C145 150 150 197 173 174"
			 stroke="#233a22" stroke-width="16" stroke-linecap="round" fill="none"/>
			<path fill="#31beff" stroke="#048bc9" stroke-width="4" d="M179 26 Q148 60 175 71 Q205 76 179 26Z"/>
			<ellipse cx="175" cy="56" rx="4" ry="7" fill="#d3fbff"/>
			""",
			"""<path d="M126 133 L123 110 Q84 108 86 71 Q125 71 128 95 Q135 63 175 66 Q181 108 135 110 L137 133Z" fill="#18ae75"/>
			<path d="M125 105 L104 87 M134 101 L159 82" fill="none" stroke-width="4" stroke-linecap="round"/>"""
		),
		_make(
			5, "心动", "#ff77aa", "#ffbace", "#ff418e", "ff67bc", "ff95ca",
			"心动引力", "charm",
			"牵引前方 5.8 米、88° 内的对手，降低自身百分比", "",
			"""
			<path d="M75 81 C39 37 0 99 74 140 C151 98 110 40 75 81Z M181 81 C145 40 105 98 182 140 C256 99 217 37 181 81Z"
			 fill="#eb1247" stroke="#9f103d" stroke-width="8" stroke-linejoin="round"/>
			<path d="M43 91 Q46 80 56 80 M149 91 Q152 80 162 80" stroke="#ffbac8" stroke-width="8" stroke-linecap="round" fill="none"/>
			<path d="M60 154 Q128 172 196 154 Q190 215 128 222 Q66 215 60 154" fill="#4d1533"/>
			<path d="M88 202 Q128 172 168 202 Q128 232 88 202" fill="#ff4565"/>
			<g fill="#f34177"><ellipse cx="44" cy="148" rx="19" ry="10"/><ellipse cx="212" cy="148" rx="19" ry="10"/></g>
			""",
			"""<path d="M129 80 C107 52 66 88 131 137 C199 85 154 52 129 80Z" fill="#ee1758"/>
			<path d="M105 94 Q106 85 114 85" fill="none" stroke-width="5" stroke-linecap="round"/>"""
		),
	]


static func get_visual(hero_id: int) -> HeroVisual:
	_ensure()
	return _visuals[posmod(hero_id, _visuals.size())]


static func count() -> int:
	_ensure()
	return _visuals.size()


static func hero_name(hero_id: int) -> String:
	return get_visual(hero_id).display_name


static func tint(hero_id: int) -> Color:
	return get_visual(hero_id).color


static func skill_sfx(hero_id: int) -> String:
	return get_visual(hero_id).skill_sfx


static func sweep_title(hero_id: int) -> String:
	return get_visual(hero_id).sweep_title
