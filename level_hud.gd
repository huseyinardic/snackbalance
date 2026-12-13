class_name LevelHud
extends Control

# Oyun arayüzü (UI CanvasLayer'ın altında, tam ekran, dokunuşu yutmaz):
#   üstte büyük seviye başlığı + yiyecek simgelerinden ilerleme şeridi
#   (sayı yerine simge — "3 / 6" seviye numarasıyla karışıyordu), ipucu,
#   ortada büyük "Dengede tut" geri sayımı, seviye bitince kutlama (konfeti,
#   büyük yazı), kaybedince kart, yeni seviyede giriş kartı (yeni yiyecek simgesiyle).
# Oyun mantığı main.gd'de; bu sadece gösterir.

const GOLD := Color(1.0, 0.84, 0.35)
const OUTLINE := Color(0.16, 0.24, 0.16, 0.8)
const PAUSE_DAY := Color(0.22, 0.27, 0.36)
const PAUSE_SUNSET := Color(0.36, 0.6, 0.34)
const CONFETTI_COLORS := [Color(0.98, 0.36, 0.36), Color(1.0, 0.8, 0.25), Color(0.35, 0.8, 0.45),
	Color(0.35, 0.6, 0.98), Color(0.9, 0.45, 0.9)]

var _bold: Font = preload("res://fonts/Fredoka-Bold.ttf")
var _med: Font = preload("res://fonts/Fredoka-Medium.ttf")

var _title: Label
var _progress: QueueBar
var _hint: Label
var _hold_box: VBoxContainer
var _hold_num: Label
var _banner: Control
var _banner_title: Label
var _banner_sub: Label
var _trick_box: PanelContainer   # kayıp kartında kaybın nedenine göre numara ipucu (krem plaka)
var _trick_label: Label
var _intro: Control
var _intro_title: Label
var _intro_hint: Label
var _intro_icon: FoodIcon
var _confetti: CPUParticles2D
var _placed := -1
var _hold_shown := -1
var _intro_tween: Tween
var _swap: SwapButton
var _swap_pulse: Tween
var _lesson_dim: ColorRect        # Swap dersi: her şey kararır, yalnız Swap düğmesi parlak
var _lesson_label: Label
var _lives: LivesView
var _fly_heart: FlyingHeart
var _fly_tween: Tween
var _card_box: VBoxContainer
var _total: HBoxContainer
var _total_label: Label
var _stars: StarsRow
var _ribbon: Ribbon
var _card_panda: PandaArt
var _extras: Label             # yıldız dışı ödüller (zor bölüm, sandık, seri) tek satır
var _row_a: HBoxContainer       # büyük ana düğme
var _row_b: HBoxContainer       # ikinci düğme + ev
var _new_theme: Label
var _race_line: Label
var _race_pop: Control
var _race_pop_title: Label
var _race_pop_sub: Label
var _race_pop_board: RaceBoard
var _race_pop_msg: Label
var _race_pop_btn: UiKit.Btn
var _ask_pop: Control           # kazanma kartından sonra bildirim izni sorusu
var _btn_ad: UiKit.Btn
var _btn_main: UiKit.Btn
var _btn_home: UiKit.Btn
var _pause_btn: UiKit.Btn
var _pause: Control
var _won := false
var _streak: StreakBadge
var _streak_risk := 0           # kaybedilen seri (Continue korursa geri gelir)
var _lose_offer := ""
var _tip := ""                  # kaybedince gösterilecek ipucu (Continue teklifi yoksa)
var top_inset := 0.0   # çentik payı (main.gd oyun kamerasını buna göre yerleştirir)

signal next_pressed
signal retry_pressed
signal home_pressed
signal double_pressed
signal swap_ad_pressed
signal continue_pressed
signal pause_pressed
signal resume_pressed
signal race_continue
signal reminder_answer(yes: bool)

# Küçük yiyecek simgesi: yiyeceğin kendi çizimi (Food.paint) kutuya sığdırılır.
class FoodIcon extends Control:
	var kind := 0
	var golden := false     # Panda Yarışı: bu yiyecek altın bambu taşıyor
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var k := minf(size.x / 84.0, size.y / 66.0)
		draw_set_transform(size / 2.0 + Vector2(0, 3.0 * k), 0.0, Vector2(k, k))
		Food.paint(self, kind)
		if golden:
			draw_set_transform(Vector2.ZERO)
			Race.coin(self, Vector2(size.x - 7.0, 7.0), 10.0)

# Galibiyet serisi rozeti (sağ üst, duraklat düğmesinin simetriği): alev + "x3".
# Kazanınca bir sayı artar ve zıplar.
class StreakBadge extends Control:
	var count := 0
	var font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_count(n: int, animate: bool) -> void:
		count = n
		visible = n >= GameData.WIN_STREAK_SHOW
		queue_redraw()
		if animate and visible:
			pivot_offset = size / 2.0
			scale = Vector2(1.35, 1.35)
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.4) 				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.2, 0.1, 0.28)
		sb.set_corner_radius_all(int(size.y / 2.0))
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		UiKit.flame(self, Vector2(36.0, size.y / 2.0 + 8.0), 15.0, true)
		var t := "x%d" % count
		var y := size.y / 2.0 + 15.0
		draw_string_outline(font, Vector2(58.0, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, 10, OUTLINE)
		draw_string(font, Vector2(58.0, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color.WHITE)

# Pandanın canları (sol alt, Swap'ın simetriği): mini panda yüzü + kalpler.
# Çarpınca pandanın başından kırık kalp buraya uçar, kalp çatlayıp sönük griye
# döner; son kalp kırmızı nabız gibi atar ("dikkat, son hakkın").
class LivesView extends Control:
	var max_lives := 2
	var lives := 2
	var _t := 0.0
	var _shake := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func heart_center(i: int) -> Vector2:
		return Vector2(84.0 + i * 50.0, size.y / 2.0)

	func _process(delta: float) -> void:
		_t += delta
		_shake = maxf(0.0, _shake - delta * 30.0)
		if lives == 1 or _shake > 0.0:
			queue_redraw()

	func shake() -> void:
		_shake = 7.0

	func _draw() -> void:
		var off := Vector2(randf_range(-_shake, _shake), 0.0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.2, 0.1, 0.28)
		sb.set_corner_radius_all(int(size.y / 2.0))
		draw_style_box(sb, Rect2(off, size))
		_face(Vector2(36, size.y / 2.0) + off)
		for i in max_lives:
			var alive := i < lives
			var s := 1.0
			if alive and lives == 1:
				s += 0.16 * (0.5 + 0.5 * sin(_t * 7.0))
			LivesView.heart(self, heart_center(i) + off, 17.0 * s, alive)

	func _face(c: Vector2) -> void:
		var ink := Color(0.17, 0.14, 0.16)
		for x in [-14.0, 14.0]:
			draw_circle(c + Vector2(x, -15), 8.5, ink)
		draw_circle(c, 21.0, ink)
		draw_circle(c, 18.5, Color(0.99, 0.98, 0.96))
		ArtUtil.ellipse(self, c + Vector2(-7.5, 0), 5.0, 7.0, 0.55, Color(0.19, 0.17, 0.2))
		ArtUtil.ellipse(self, c + Vector2(7.5, 0), 5.0, 7.0, -0.55, Color(0.19, 0.17, 0.2))
		for x in [-7.0, 7.0]:
			draw_circle(c + Vector2(x, -1), 2.6, Color.WHITE)
			draw_circle(c + Vector2(x, -0.5), 1.4, ink)
		ArtUtil.ellipse(self, c + Vector2(0, 7), 2.6, 1.9, 0.0, ink)
		if lives < max_lives:   # yara bandı
			var bc := c + Vector2(6, -14)
			ArtUtil.ellipse(self, bc, 7.5, 3.0, -0.5, Color(0.98, 0.82, 0.62))

	# Kalp: iki daire + üçgen, koyu kontur; sönmüşse gri ve ortasından çatlak.
	static func heart(ci: CanvasItem, c: Vector2, r: float, alive: bool) -> void:
		var ink := Color(0.25, 0.12, 0.14, 0.9)
		var col := Color(0.96, 0.28, 0.34) if alive else Color(0.62, 0.62, 0.64, 0.75)
		for layer in 2:
			var k := r + (3.0 if layer == 0 else 0.0)
			var cc: Color = ink if layer == 0 else col
			ci.draw_circle(c + Vector2(-r * 0.5, -r * 0.25), k * 0.56, cc)
			ci.draw_circle(c + Vector2(r * 0.5, -r * 0.25), k * 0.56, cc)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 1.02, -r * 0.08),
				c + Vector2(k * 1.02, -r * 0.08), c + Vector2(0, r * 0.95 + (k - r) * 1.3)]), cc)
		if alive:
			ci.draw_circle(c + Vector2(-r * 0.55, -r * 0.45), r * 0.18, Color(1, 1, 1, 0.65))
		else:
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.55), c + Vector2(-r * 0.2, -r * 0.1),
				c + Vector2(r * 0.18, r * 0.2), c + Vector2(0, r * 0.7)]), ink, 2.2, true)

# Pandanın başından göstergeye uçan kalp.
class FlyingHeart extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		LivesView.heart(self, Vector2.ZERO, 17.0, true)

# Üst şerit (2026-12-13): solda havada bekleyenden SONRA gelecek en çok 3 yiyecek (ilki büyük ve
# yeşil halkalı, sonra küçülür; Panda Yarışı altın jetonu simgenin köşesinde), sağda bölmeli
# ilerleme + "6/11". Eski 12 minik simgenin yerine: okunur ve planlama bilgisi korunur.
class QueueBar extends Control:
	var q: Array = []          # [[tür, altın mı], ...]
	var done := 0
	var target := 1
	var flash := 0.0:          # yeni dolan bölme parlar (1 → 0)
		set(v):
			flash = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_queue(items: Array) -> void:
		if items != q:
			q = items.duplicate(true)
			queue_redraw()
	func _draw() -> void:
		var sb := UiKit.panel_style(Color(1.0, 0.98, 0.93, 0.95), int(size.y / 2.0))
		sb.shadow_size = 6
		sb.set_border_width_all(3)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var cy := size.y / 2.0
		var cx := [46.0, 108.0, 158.0]
		var rr := [29.0, 23.0, 18.0]
		var ks := [0.62, 0.48, 0.37]
		for i in mini(q.size(), 3):
			var c := Vector2(cx[i], cy)
			draw_circle(c, rr[i], Color(0.86, 0.94, 0.89) if i == 0 else Color(0.91, 0.94, 0.91))
			if i == 0:
				draw_arc(c, rr[i], 0.0, TAU, 32, UiKit.GREEN, 3.0, true)
			draw_set_transform(c + Vector2(0, 3), 0.0, Vector2(ks[i], ks[i]))
			Food.paint(self, q[i][0])
			draw_set_transform(Vector2.ZERO)
			if q[i][1]:
				Race.coin(self, c + Vector2(rr[i] * 0.75, -rr[i] * 0.75), 9.0 if i == 0 else 7.0)
		var txt := "%d/%d" % [mini(done, target), target]
		var tw := UiKit.BOLD.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var x0 := 196.0
		var w := size.x - x0 - tw - 34.0
		var gap := 4.0 if target <= 16 else 2.0
		var sw := (w - gap * (target - 1)) / float(target)
		for i in target:
			var r := Rect2(Vector2(x0 + i * (sw + gap), cy - 9.0), Vector2(sw, 18))
			var s2 := StyleBoxFlat.new()
			s2.bg_color = UiKit.GREEN if i < done else Color(0.86, 0.84, 0.8)
			if i == done - 1 and flash > 0.0:
				s2.bg_color = UiKit.GREEN.lerp(Color(0.75, 1.0, 0.6), flash)
				r = r.grow(3.0 * flash)
			s2.set_corner_radius_all(6)
			draw_style_box(s2, r)
		draw_string(UiKit.BOLD, Vector2(size.x - tw - 22.0, cy + 11.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UiKit.INK)

# Kartın başlık kurdelesi (yeşil: kazandın, kırmızı: kaybettin); uzun yazı küçülür.
class Ribbon extends Control:
	var text := ""
	var col := UiKit.GREEN
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x
		for s in [-1.0, 1.0]:      # kurdele uçları
			var x: float = w / 2.0 + s * (w / 2.0 - 20.0)
			var tail := PackedVector2Array([Vector2(x, 22), Vector2(x + s * 30, 22), Vector2(x + s * 14, 52),
				Vector2(x + s * 30, 82), Vector2(x, 82)])
			draw_colored_polygon(tail, col.darkened(0.3))
			var tl := tail.duplicate()
			tl.append(tail[0])
			draw_polyline(tl, UiKit.INK, 4.0, true)
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(18)
		sb.border_color = UiKit.INK
		sb.set_border_width_all(4)
		draw_style_box(sb, Rect2(20, 6, w - 40, 84))
		var hi := StyleBoxFlat.new()
		hi.bg_color = Color(1, 1, 1, 0.2)
		hi.set_corner_radius_all(12)
		draw_style_box(hi, Rect2(30, 14, w - 60, 26))
		var fs := 50
		var tw := UiKit.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > w - 90.0:
			fs = maxi(26, int(fs * (w - 90.0) / tw))
		var y := 48.0 + fs * 0.36
		draw_string_outline(UiKit.BOLD, Vector2(20, y), text, HORIZONTAL_ALIGNMENT_CENTER, w - 40, fs, maxi(8, fs / 4), col.darkened(0.5))
		draw_string(UiKit.BOLD, Vector2(20, y), text, HORIZONTAL_ALIGNMENT_CENTER, w - 40, fs, Color.WHITE)

# Kazanma kartının üç yıldızı: Level complete / No panda hits / No drops (ortadaki büyük, yayla),
# altlarında adı ve bambu puanı. Kaçan yıldız ve puanı gri. anim 0 → 3: sırayla "pop".
class StarsRow extends Control:
	var got := [true, true, true]
	var names := ["Level complete", "No panda hits", "No drops"]
	var pts := [10, 5, 5]
	var anim := 3.0:
		set(v):
			anim = v
			queue_redraw()
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	static func _back(t: float) -> float:
		if t <= 0.0:
			return 0.0
		var u := t - 1.0
		return 1.0 + 2.70158 * u * u * u + 1.70158 * u * u
	func _star(c: Vector2, r: float, col: Color) -> void:
		var p := PackedVector2Array()
		for i in 10:
			var a := -PI / 2.0 + PI * i / 5.0
			p.append(c + Vector2.from_angle(a) * (r if i % 2 == 0 else r * 0.5))
		draw_colored_polygon(p, col)
	func _draw() -> void:
		var w := size.x
		var cs := [Vector2(w * 0.19, 86), Vector2(w * 0.5, 62), Vector2(w * 0.81, 86)]
		var rs := [50.0, 64.0, 50.0]
		for i in 3:
			var c: Vector2 = cs[i]
			var on: bool = got[i]
			# kaçan yıldız beklemeden gri durur; kazanılanlar sırayla büyüyerek gelir
			var k: float = _back(clampf(anim - i * 0.8, 0.0, 1.0)) if on else 1.0
			var r: float = rs[i] * k
			if r > 1.0:
				_star(c + Vector2(0, 6), r + 7.0, UiKit.INK)
				_star(c, r + 7.0, UiKit.INK)
				_star(c, r, UiKit.GOLD if on else Color(0.80, 0.78, 0.74))
				_star(c + Vector2(-r * 0.08, -r * 0.1), r * 0.55, Color(1, 0.95, 0.7) if on else Color(0.87, 0.85, 0.82))
			var name := tr(names[i])
			var fs := 22
			var nw := UiKit.BOLD.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if nw > w * 0.32:
				fs = maxi(14, int(fs * w * 0.32 / nw))
			draw_string(UiKit.BOLD, Vector2(c.x - w * 0.17, 166), name, HORIZONTAL_ALIGNMENT_CENTER, w * 0.34, fs,
				Color(0.35, 0.3, 0.28) if on else Color(0.62, 0.6, 0.58))
			var pr := Rect2(Vector2(c.x - 52, 180), Vector2(104, 38))
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.86, 0.95, 0.80) if on else Color(0.92, 0.91, 0.89)
			sb.set_corner_radius_all(19)
			sb.border_color = Color(0.55, 0.78, 0.45) if on else Color(0.80, 0.78, 0.75)
			sb.set_border_width_all(3)
			draw_style_box(sb, pr)
			UiKit.bamboo(self, pr.position + Vector2(26, 19), 26.0)
			draw_string(UiKit.BOLD, pr.position + Vector2(44, 28), "+%d" % pts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
				Color(0.25, 0.55, 0.2) if on else Color(0.62, 0.6, 0.58))

# İpucu kutusunun solundaki sarı "!" rozeti.
class TipIcon extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(60, 60)
	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 28.0, UiKit.GOLD)
		draw_arc(c, 28.0, 0.0, TAU, 32, Color(0.85, 0.62, 0.2), 3.0, true)
		draw_string(UiKit.BOLD, Vector2(0, c.y + 14.0), "!", HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, UiKit.INK)

# Kartta bambu simgesi (toplam ödülün yanında).
class BambooIcon extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		UiKit.bamboo(self, size / 2.0, size.y)

# Swap yardımcısı: daire içinde sandviç + dönen oklar, sağ üstte kalan hak rozeti,
# altında "Swap" yazısı. Dokunuşu main.gd konumdan yakalar (burası sadece çizer) —
# böylece düğmeye dokunmak yiyeceği de bırakmaz.
class SwapButton extends Control:
	var count := 0
	var active := false
	var font: Font
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := size.x / 2.0
		var c := Vector2(r, r)
		draw_circle(c, r, Color(1.0, 0.84, 0.35, 0.95) if active else Color(0.1, 0.2, 0.1, 0.28))
		var ink := Color(0.35, 0.22, 0.1) if active else Color(1, 1, 1, 0.45)
		for a0 in [PI * 1.1, PI * 0.1]:
			var a1: float = a0 + PI * 0.7
			draw_arc(c, r * 0.8, a0, a1, 16, ink, 5.0, true)
			var p := c + Vector2.from_angle(a1) * r * 0.8
			var t := Vector2.from_angle(a1 + PI / 2.0)
			var n := Vector2.from_angle(a1)
			draw_colored_polygon(PackedVector2Array([p + t * 11.0, p - n * 8.0, p + n * 8.0]), ink)
		draw_set_transform(c + Vector2(0, 2), 0.0, Vector2(0.68, 0.68))
		Food.paint(self, Food.Kind.SANDWICH)
		draw_set_transform(Vector2.ZERO)
		var b := c + Vector2(r * 0.78, -r * 0.78)
		draw_circle(b, 19.0, Color(0.9, 0.3, 0.28) if count > 0 else Color(0.45, 0.45, 0.45))
		draw_string(font, b + Vector2(-19, 9), str(count), HORIZONTAL_ALIGNMENT_CENTER, 38, 26, Color.WHITE)
		draw_string_outline(font, Vector2(0, size.y - 4), tr("Swap"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, 6, OUTLINE)
		draw_string(font, Vector2(0, size.y - 4), tr("Swap"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 26,
			Color.WHITE if active else Color(1, 1, 1, 0.7))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title = _label("", _bold, 46, Color.WHITE)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 34.0
	_title.offset_bottom = 94.0
	_shadow(_title)
	add_child(_title)

	_progress = QueueBar.new()
	_progress.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_progress.offset_left = 124.0
	_progress.offset_right = -124.0
	_progress.offset_top = 110.0
	_progress.offset_bottom = 178.0
	add_child(_progress)

	_hint = _label("", _med, 26, Color(1, 1, 1, 0.8))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_top = 186.0
	_hint.offset_bottom = 224.0
	add_child(_hint)

	_hold_box = VBoxContainer.new()
	_hold_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hold_box.offset_top = 300.0
	_hold_box.offset_bottom = 520.0
	_hold_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_hold_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_box.visible = false
	_hold_box.add_child(_label("Keep it balanced!", _bold, 40, GOLD))
	_hold_num = _label("3", _bold, 140, Color.WHITE)
	_shadow(_hold_num)
	_hold_box.add_child(_hold_num)
	add_child(_hold_box)

	# kazanma / kaybetme kartı: başlık, ödül satırları, toplam bambu, sıradaki hedef,
	# düğmeler. Perde arkadaki oyuna giden dokunuşları yutar.
	_banner = Control.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	var dim := UiKit.Blocker.new()
	dim.color = UiKit.DIM
	_banner.add_child(dim)
	# kart (2026-12-13): krem panel; üstte kurdele (LEVEL n / kayıp nedeni), üstünde panda oturur
	_card_box = VBoxContainer.new()
	_card_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := UiKit.panel_style(Color(1.0, 0.97, 0.9), 44)
	psb.set_border_width_all(5)
	psb.content_margin_left = 24
	psb.content_margin_right = 24
	psb.content_margin_top = 0
	psb.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", psb)
	panel.custom_minimum_size = Vector2(588, 0)
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 12)
	panel.add_child(inner)
	var head := Control.new()
	head.custom_minimum_size = Vector2(540, 70)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon = Ribbon.new()
	_ribbon.position = Vector2(-12, -48)
	_ribbon.size = Vector2(564, 96)
	_card_panda = PandaArt.new()
	_card_panda.position = Vector2(270, -46)
	_card_panda.scale = Vector2(1.45, 1.45)
	head.add_child(_card_panda)
	head.add_child(_ribbon)
	inner.add_child(head)
	_banner_title = _label("", _bold, 64, GOLD)
	_banner_title.add_theme_color_override("font_outline_color", UiKit.INK)
	_banner_title.add_theme_constant_override("outline_size", 14)
	inner.add_child(_banner_title)
	_stars = StarsRow.new()
	_stars.custom_minimum_size = Vector2(540, 222)
	inner.add_child(_stars)
	_extras = _label("", _bold, 28, Color(0.42, 0.36, 0.32))
	_extras.add_theme_constant_override("outline_size", 0)
	inner.add_child(_extras)
	_total = HBoxContainer.new()
	_total.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_total.alignment = BoxContainer.ALIGNMENT_CENTER
	_total.add_theme_constant_override("separation", 10)
	var bi := BambooIcon.new()
	bi.custom_minimum_size = Vector2(66, 66)
	_total.add_child(bi)
	_total_label = _label("", _bold, 62, Color(0.3, 0.62, 0.22))
	_total_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_total_label.add_theme_constant_override("outline_size", 10)
	_total.add_child(_total_label)
	inner.add_child(_total)
	_new_theme = _label("New theme: Sunset!", _bold, 32, Color(0.85, 0.45, 0.15))
	_new_theme.add_theme_constant_override("outline_size", 0)
	inner.add_child(_new_theme)
	_race_line = _label("", _bold, 32, Color(0.55, 0.32, 0.78))
	_race_line.add_theme_constant_override("outline_size", 0)
	_race_line.add_theme_constant_override("line_spacing", -6)
	inner.add_child(_race_line)
	_trick_box = PanelContainer.new()
	_trick_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(1.0, 0.93, 0.74)
	tsb.set_corner_radius_all(26)
	tsb.set_border_width_all(3)
	tsb.border_color = Color(0.9, 0.7, 0.3)
	tsb.content_margin_left = 16
	tsb.content_margin_right = 22
	tsb.content_margin_top = 12
	tsb.content_margin_bottom = 14
	tsb.anti_aliasing = true
	_trick_box.add_theme_stylebox_override("panel", tsb)
	var trow := HBoxContainer.new()
	trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trow.add_theme_constant_override("separation", 12)
	trow.add_child(TipIcon.new())
	_trick_label = Label.new()
	_trick_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_trick_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_trick_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trick_label.custom_minimum_size = Vector2(420, 0)
	_trick_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick_label.add_theme_font_override("font", _med)
	_trick_label.add_theme_font_size_override("font_size", 29)
	_trick_label.add_theme_color_override("font_color", Color(0.24, 0.17, 0.1))
	_trick_label.add_theme_constant_override("line_spacing", -2)
	trow.add_child(_trick_label)
	_trick_box.add_child(trow)
	_trick_box.visible = false
	inner.add_child(_trick_box)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(gap)
	# düğmeler: _row_a büyük ana düğme, altında açıklama, _row_b ikinci düğme + ev (_layout_buttons)
	_btn_ad = UiKit.btn("", UiKit.ORANGE, 330, 84, 34, _on_ad_btn, UiKit.ad)
	_btn_main = UiKit.btn("", UiKit.GREEN, 400, 104, 42, _on_main_btn)
	_btn_home = UiKit.btn("", UiKit.BLUE, 84, 84, 30, func(): home_pressed.emit(), UiKit.home)
	_btn_home.icon_size = 48.0
	_row_a = HBoxContainer.new()
	_row_b = HBoxContainer.new()
	for r: HBoxContainer in [_row_a, _row_b]:
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.alignment = BoxContainer.ALIGNMENT_CENTER
		r.add_theme_constant_override("separation", 18)
	inner.add_child(_row_a)
	_banner_sub = _label("", _med, 29, Color(0.42, 0.36, 0.32))
	_banner_sub.add_theme_constant_override("outline_size", 0)
	inner.add_child(_banner_sub)
	inner.add_child(_row_b)
	_card_box.add_child(panel)
	_banner.add_child(_card_box)
	add_child(_banner)

	# oyun sırasında sol üstte duraklat
	_pause_btn = UiKit.btn("", PAUSE_DAY, 88, 88, 30, func(): pause_pressed.emit(), UiKit.pause)
	_pause_btn.icon_size = 72.0
	_pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_pause_btn.offset_left = 22.0
	_pause_btn.offset_right = 110.0
	_pause_btn.offset_top = 30.0
	_pause_btn.offset_bottom = 118.0
	add_child(_pause_btn)
	move_child(_pause_btn, _banner.get_index())   # kazan/kaybet kartının altında

	_streak = StreakBadge.new()
	_streak.font = _bold
	_streak.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_streak.offset_left = -152.0
	_streak.offset_right = -22.0
	_streak.offset_top = 38.0
	_streak.offset_bottom = 110.0
	_streak.visible = false
	add_child(_streak)
	move_child(_streak, _banner.get_index())

	# duraklatma kartı (ağaç duraklatılmışken de dokunuş alsın)
	_pause = Control.new()
	_pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause.visible = false
	var pb := UiKit.Blocker.new()
	pb.color = UiKit.DIM
	_pause.add_child(pb)
	var pbox := VBoxContainer.new()
	pbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pbox.grow_vertical = Control.GROW_DIRECTION_BOTH
	pbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pbox.add_theme_constant_override("separation", 26)
	pbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pt := _label("PAUSED", _bold, 80, Color.WHITE)
	_shadow(pt)
	pbox.add_child(pt)
	var resume := UiKit.btn("Resume", UiKit.GREEN, 380, 108, 44, func(): resume_pressed.emit(), UiKit.play)
	resume.icon_size = 56.0
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pbox.add_child(resume)
	var ph := UiKit.btn("Home", UiKit.BLUE, 380, 108, 44, func(): home_pressed.emit(), UiKit.home)
	ph.icon_size = 50.0
	ph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pbox.add_child(ph)
	_pause.add_child(pbox)
	add_child(_pause)

	# yeni seviye giriş kartı
	_intro = VBoxContainer.new()
	_intro.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_intro.offset_top = 330.0
	_intro.offset_bottom = 640.0
	(_intro as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(_intro as VBoxContainer).add_theme_constant_override("separation", 10)
	_intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.visible = false
	_intro_title = _label("", _bold, 84, Color.WHITE)
	_shadow(_intro_title)
	_intro.add_child(_intro_title)
	_intro_icon = FoodIcon.new()
	_intro_icon.custom_minimum_size = Vector2(150, 110)
	_intro_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_intro.add_child(_intro_icon)
	_intro_hint = _label("", _bold, 34, GOLD)
	_shadow(_intro_hint)
	_intro.add_child(_intro_hint)
	add_child(_intro)

	_confetti = CPUParticles2D.new()
	_confetti.emitting = false
	_confetti.one_shot = true
	_confetti.amount = 90
	_confetti.lifetime = 2.4
	_confetti.explosiveness = 0.85
	_confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_confetti.emission_rect_extents = Vector2(360, 10)
	_confetti.direction = Vector2(0, 1)
	_confetti.spread = 35.0
	_confetti.initial_velocity_min = 120.0
	_confetti.initial_velocity_max = 420.0
	_confetti.gravity = Vector2(0, 520)
	_confetti.angular_velocity_min = -360.0
	_confetti.angular_velocity_max = 360.0
	_confetti.scale_amount_min = 7.0
	_confetti.scale_amount_max = 12.0
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray(CONFETTI_COLORS)
	_confetti.color_initial_ramp = g
	add_child(_confetti)

	_swap = SwapButton.new()
	_swap.font = _bold
	_swap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_swap.offset_left = -150.0
	_swap.offset_right = -30.0
	_swap.offset_top = -200.0
	_swap.offset_bottom = -50.0
	_swap.visible = false
	add_child(_swap)
	move_child(_swap, _banner.get_index())   # kazan/kaybet kartının altında

	# canlar: Swap düğmesinin simetriği, dairesinin ortasıyla aynı hizada
	_lives = LivesView.new()
	_lives.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_lives.offset_left = 24.0
	_lives.offset_right = 24.0 + 142.0
	_lives.offset_top = -172.0
	_lives.offset_bottom = -108.0
	add_child(_lives)
	move_child(_lives, _banner.get_index())
	_fly_heart = FlyingHeart.new()
	_fly_heart.visible = false
	add_child(_fly_heart)

	_build_race_pop()
	_build_ask_pop()
	_apply_top_inset()

# Seviye sonu Panda Yarışı kartı (kazanma kartının üstünde): yarış açılınca tanıtım,
# sıralamada yükselince oyuncunun satırı geçtiği rakiplerin üstüne kayar.
func _build_race_pop() -> void:
	_race_pop = Control.new()
	_race_pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_race_pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_pop.visible = false
	var block := UiKit.Blocker.new()
	block.color = Color(0, 0, 0, 0.5)
	_race_pop.add_child(block)
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UiKit.panel_style())
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.offset_left = -330.0
	card.offset_right = 330.0
	card.offset_top = -380.0
	card.offset_bottom = 380.0
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	_race_pop_title = UiKit.ink_label("", UiKit.BOLD, 50)
	box.add_child(_race_pop_title)
	_race_pop_sub = UiKit.ink_label("", UiKit.BOLD, 28, Color(0.55, 0.35, 0.85))
	box.add_child(_race_pop_sub)
	_race_pop_board = RaceBoard.new()
	_race_pop_board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_race_pop_board)
	_race_pop_msg = UiKit.ink_label("", UiKit.BOLD, 32, Color(0.85, 0.45, 0.1))
	_race_pop_msg.add_theme_constant_override("line_spacing", -4)
	box.add_child(_race_pop_msg)
	_race_pop_btn = UiKit.btn("", UiKit.GREEN, 360, 100, 44, _on_race_pop_btn, UiKit.play)
	_race_pop_btn.icon_size = 50.0
	_race_pop_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_race_pop_btn)
	margin.add_child(box)
	card.add_child(margin)
	_race_pop.add_child(card)
	add_child(_race_pop)

# p: main._race_pop — title, sub, msg, button, old (standings), new (standings), animate.
func show_race(p: Dictionary) -> void:
	_race_pop_title.text = p["title"]
	_race_pop_sub.text = p["sub"]
	_race_pop_msg.text = p["msg"]
	_race_pop_btn.text = p["button"]
	_race_pop_board.set_window(p["old"], p["new"])
	_race_pop_board.k = 0.0 if p["animate"] else 1.0
	_race_pop.visible = true
	var card: Control = _race_pop.get_child(1)
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(0.7, 0.7)
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_race_pop_msg.modulate.a = 0.0 if p["animate"] else 1.0
	if p["animate"]:
		var t := create_tween()
		t.tween_interval(0.45)
		t.tween_callback(func(): Sfx.play("reward", -3.0))
		t.tween_property(_race_pop_board, "k", 1.0, 1.0)
		t.tween_property(_race_pop_msg, "modulate:a", 1.0, 0.2)
	else:
		Sfx.play("reward", -3.0)

func _on_race_pop_btn() -> void:
	_race_pop.visible = false
	race_continue.emit()

class GiftIcon extends Control:
	func _draw() -> void:
		UiKit.gift(self, size / 2.0, size.y)

# Bildirim sorusu (hediye panelindekinin aynısı, oyun içinde): hediye kutusu, soru, iki düğme.
func _build_ask_pop() -> void:
	_ask_pop = Control.new()
	_ask_pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ask_pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask_pop.visible = false
	var block := UiKit.Blocker.new()
	block.color = Color(0, 0, 0, 0.5)
	_ask_pop.add_child(block)
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UiKit.panel_style())
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.offset_left = -310.0
	card.offset_right = 310.0
	card.offset_top = -210.0
	card.offset_bottom = 210.0
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	var gift := GiftIcon.new()
	gift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gift.custom_minimum_size = Vector2(120, 110)
	gift.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(gift)
	var q := UiKit.ink_label("Want a reminder when\nyour next gift is ready?", UiKit.BOLD, 34, Color(0.85, 0.45, 0.1))
	box.add_child(q)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.add_child(UiKit.btn("REMIND ME", UiKit.GREEN, 270, 92, 34, _on_ask.bind(true)))
	row.add_child(UiKit.btn("NO THANKS", UiKit.GREY, 220, 92, 28, _on_ask.bind(false)))
	box.add_child(row)
	margin.add_child(box)
	card.add_child(margin)
	_ask_pop.add_child(card)
	add_child(_ask_pop)

func show_reminder_ask() -> void:
	_ask_pop.visible = true
	var card: Control = _ask_pop.get_child(1)
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(0.7, 0.7)
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("reward", -3.0)

func _on_ask(yes: bool) -> void:
	if not _ask_pop.visible:
		return
	_ask_pop.visible = false
	reminder_answer.emit(yes)

func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	# açık (gündüz) zeminde okunsun: koyu kontur
	l.add_theme_constant_override("outline_size", maxi(6, size / 5))
	l.add_theme_color_override("font_outline_color", OUTLINE)
	return l

func _shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	l.add_theme_constant_override("shadow_offset_y", 4)

func _pulse(l: Label) -> void:
	var t := create_tween().set_loops()
	t.tween_property(l, "modulate:a", 0.45, 0.7).set_trans(Tween.TRANS_SINE)
	t.tween_property(l, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE)

# Çentikli telefonlarda üst öğeleri durum çubuğunun altına it.
func _apply_top_inset() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return
	var inset: float = float(safe.position.y) * get_viewport_rect().size.y / float(win.y)
	if inset <= 0.0:
		return
	top_inset = inset
	for c: Control in [_title, _progress, _hint, _pause_btn, _streak]:
		c.offset_top += inset
		c.offset_bottom += inset

# --- main.gd'nin çağırdıkları ---

# golden: altın bambulu yiyeceklerin sıra no'ları (Panda Yarışı; yoksa boş).
func setup_level(level: int, foods: Array, hint: String, golden: Array = []) -> void:
	_title.text = tr("LEVEL %d") % level
	_hint.text = hint
	# duraklat: gündüzde gri-mavi (yeşil bambulara karışmasın), Sunset'te yeşil (mor bambularda net)
	_pause_btn.color = PAUSE_DAY if GameData.theme == "day" else PAUSE_SUNSET
	_pause_btn.queue_redraw()
	_progress.target = foods.size()
	_progress.q = []
	_placed = -1
	set_progress(0)
	hide_hold()
	hide_banner()

# İlerleme şeridi: yerleşen kadar bölme yeşil; yeni dolan bölme kısa parlar.
func set_progress(placed: int) -> void:
	if placed == _placed:
		return
	var grew := placed > _placed and _placed >= 0
	_placed = placed
	_progress.done = placed
	_progress.flash = 1.0 if grew else 0.0
	if grew:
		create_tween().tween_property(_progress, "flash", 0.0, 0.35)

# Sıradaki en çok 3 yiyecek [[tür, altın mı], ...] (main._queue_preview).
func set_queue(items: Array) -> void:
	_progress.set_queue(items)

func set_win_streak(n: int, animate: bool) -> void:
	_streak.set_count(n, animate)

func set_hint(text: String) -> void:
	_hint.text = text

func show_hold(seconds_left: int) -> void:
	_hold_box.visible = true
	if seconds_left != _hold_shown:
		_hold_shown = seconds_left
		Sfx.play("tick_last" if seconds_left == 1 else "tick")
		_hold_num.text = str(seconds_left)
		_hold_num.pivot_offset = _hold_num.size / 2.0
		_hold_num.scale = Vector2(1.6, 1.6)
		create_tween().tween_property(_hold_num, "scale", Vector2.ONE, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func hide_hold() -> void:
	_hold_box.visible = false
	_hold_shown = -1

# rewards: [[yazı, miktar], ...] (GameData.level_rewards + sandık/seri); goal: artık kartta
# gösterilmiyor (giydir düğmesindeki rozet söylüyor), imza main.gd ile uyumlu kalsın diye duruyor.
func show_win(level: int, rewards: Array, total: int, perfect: bool, _goal_info: Dictionary, _bamboo: int,
		new_theme: bool, offer_double: bool) -> void:
	_trick_box.visible = false
	hide_hold()
	_won = true
	# üç yıldız: Level complete (+Hard level) / No panda hits / No drops; geri kalanlar tek satır
	var got := [true, false, false]
	var pts := [0, GameData.REWARD_NO_HITS, GameData.REWARD_NO_DROPS]
	var extras := []
	for r in rewards:
		match r[0]:
			"Level complete", "Hard level":
				pts[0] += r[1]
			"No panda hits":
				got[1] = true
			"No drops":
				got[2] = true
			_:
				extras.append("%s +%d" % [tr(r[0]), r[1]])
	_stars.got = got
	_stars.pts = pts
	_stars.names = ["Complete", "No hits", "No drops"]
	_stars.visible = true
	_stars.anim = 0.0
	var st := create_tween()
	st.tween_interval(0.3)
	st.tween_property(_stars, "anim", 3.0, 1.6)
	var stars_won := 0
	for i in 3:
		if got[i]:
			Sfx.play_later(0.4 + i * 0.53, "pop", -4.0 + stars_won)
			stars_won += 1
	_extras.text = "   ".join(extras)
	_extras.visible = not extras.is_empty()
	_total.visible = true
	set_win_total(total, false)
	_total.modulate.a = 0.0
	var tt := create_tween()
	tt.tween_interval(1.7)
	tt.tween_callback(func():
		_total.modulate.a = 1.0
		set_win_total(total, true))
	_new_theme.text = "New theme: Sunset!"
	_new_theme.visible = new_theme
	_race_line.visible = false
	_banner_sub.visible = false
	_btn_ad.visible = offer_double
	_btn_ad.text = "x2 Bamboo"
	_btn_ad.color = UiKit.ORANGE
	_btn_ad.icon = UiKit.ad
	_btn_main.text = "Next"
	_btn_main.icon = UiKit.play
	_btn_main.icon_size = 50.0
	_btn_main.color = UiKit.GREEN
	_btn_home.color = UiKit.BLUE
	_card_panda.mood = PandaArt.Mood.HAPPY
	_ribbon.text = tr("LEVEL %d") % level
	_ribbon.col = UiKit.GREEN
	_show_banner("PERFECT!" if perfect else "GREAT!", GOLD)
	_confetti.position = Vector2(get_viewport_rect().size.x / 2.0, -20.0)
	_confetti.restart()
	Sfx.play("win")
	Sfx.play_later(1.75, "reward", -3.0)

# Kazanma kartında hediye duyurusu (Aralık şapkası): tema / yarış satırının yerine geçer.
func show_gift_line(text: String) -> void:
	_new_theme.text = text
	_new_theme.visible = true

# Kazanma kartında sıradaki bölümün yeniliği (yeni tema / yarış satırı yoksa); "" = yok.
func set_next_teaser(text: String) -> void:
	if text == "" or _new_theme.visible:
		return
	_new_theme.text = text
	_new_theme.visible = true

# x2 alınınca toplam büyüyerek güncellenir, sıradaki hedef çubuğu da.
# Kazanma kartında Panda Yarışı satırı: "Race +12 (3 x4)" ve sıra değiştiyse yeni sıra.
# race: main._win sözlüğü ({} = yarış yok); opened: bu galibiyetle yarış açıldı.
func set_race_result(race: Dictionary, opened: bool) -> void:
	if opened:
		_new_theme.text = "New: Panda Race!"
		_new_theme.visible = true
	if race.is_empty():
		return
	var lines := []
	if race["points"] > 0:
		var t := tr("Race +%d") % race["points"]
		if race["mult"] > 1:
			t += tr("  (%d golden x%d)") % [race["golden"], race["mult"]]
		lines.append(t)
	if race["rank"] < race["old_rank"]:
		lines.append(tr("Up to %s place!") % I18n.ordinal(race["rank"]))
	_race_line.text = "   ".join(lines) if lines.size() == 2 and (lines[0] + lines[1]).length() < 30 else "\n".join(lines)
	_race_line.visible = not lines.is_empty()

func set_win_total(total: int, animate: bool, _bamboo: int = -1) -> void:
	_total_label.text = "+%d" % total
	if animate:
		_total.pivot_offset = _total.size / 2.0
		_total.scale = Vector2(1.5, 1.5)
		create_tween().tween_property(_total, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func set_ad_visible(on: bool) -> void:
	_btn_ad.visible = on
	_layout_buttons()

# Düğme yerleşimi: büyük ana düğme üstte (kazanınca Next; kaybedince teklif varsa Continue /
# +1 Swap), altında ikinci düğme + ev. İkinci düğme yoksa ev ana düğmenin yanına geçer.
func _layout_buttons() -> void:
	var primary: UiKit.Btn = _btn_main
	var second: UiKit.Btn = null
	if _won:
		if _btn_ad.visible:
			second = _btn_ad
	elif _lose_offer != "":
		primary = _btn_ad
		second = _btn_main
	for b: UiKit.Btn in [_btn_ad, _btn_main, _btn_home]:
		if b.get_parent():
			b.get_parent().remove_child(b)
	_size_btn(primary, 400.0 if second else 330.0, 104.0, 42 if primary.text.length() <= 9 else 36)
	primary.icon_size = 50.0
	if second:
		_row_a.add_child(primary)
		_size_btn(second, 330.0, 84.0, 32)
		second.icon_size = 44.0
		_row_b.add_child(second)
		_size_btn(_btn_home, 84.0, 84.0, 30)
		_row_b.add_child(_btn_home)
	else:
		_size_btn(_btn_home, 104.0, 104.0, 30)
		_row_a.add_child(_btn_home)
		_row_a.add_child(primary)
	_row_b.visible = second != null
	for b in [_btn_ad, _btn_main, _btn_home]:
		b.queue_redraw()

func _size_btn(b: UiKit.Btn, w: float, h: float, fs: int) -> void:
	b.custom_minimum_size = Vector2(w, h)
	b.size = Vector2(w, h)
	b.font_size = fs

# offer: "" | "swap" | "continue_panda" | "continue_tilt" (+ "_free": reklamsız) (main.gd _lose_offer)
# streak_lost: bu kayıpla sıfırlanan galibiyet serisi (Continue teklifi varsa "koru" yazar).
func show_lose(reason: String, offer: String = "", tip: String = "", streak_lost: int = 0, trick: String = "") -> void:
	hide_hold()
	_trick_label.text = tr(trick)
	_trick_box.visible = trick != ""
	_won = false
	_tip = tip
	_streak_risk = streak_lost
	_stars.visible = false
	_extras.visible = false
	_total.visible = false
	_new_theme.visible = false
	_race_line.visible = false
	_btn_main.text = "Try again"
	_btn_main.icon = UiKit.retry
	_btn_main.color = UiKit.GREEN
	_btn_home.color = UiKit.BLUE   # ev her kartta aynı mavi (gri "basılamaz" gibi duruyordu)
	_card_panda.mood = PandaArt.Mood.HIT if reason.contains("panda") else PandaArt.Mood.WORRIED
	_ribbon.text = tr(reason)
	_ribbon.col = Color(0.9, 0.36, 0.33)
	set_lose_offer(offer)
	_show_banner("", Color(1.0, 0.5, 0.45))

# Kaybetme kartındaki reklam teklifi (ödüllü reklam sonradan yüklenirse de çağrılır).
# Continue teklifi varsa alt satır ne kazanılacağını söyler, yoksa varsa ipucu kalır.
func set_lose_offer(offer: String) -> void:
	_lose_offer = offer
	_btn_ad.visible = offer != ""
	_btn_ad.text = "+1 Swap" if offer == "swap" else "Continue"
	# reklamsız Continue yeşil ve oynat simgeli: reklam düğmesiyle karışmasın
	var free := offer.ends_with("_free")
	_btn_ad.color = UiKit.GREEN if free else UiKit.ORANGE
	_btn_main.color = UiKit.BLUE if free else UiKit.GREEN   # yeşil Continue'nun altında ikinci yeşil olmasın
	_btn_ad.icon = UiKit.play if free else UiKit.ad
	var sub := tr(_tip)
	if offer.begins_with("continue_panda"):
		sub = tr("Get 1 more heart!")
	elif offer.begins_with("continue_tilt"):
		sub = tr("Undo your last snack!")
	if offer.begins_with("continue") and _streak_risk >= GameData.WIN_STREAK_SHOW:
		sub += tr("\nKeep your x%d win streak!") % _streak_risk
	_banner_sub.text = sub
	_banner_sub.visible = sub != ""
	_layout_buttons()

func _on_ad_btn() -> void:
	if _won:
		double_pressed.emit()
	elif _lose_offer.begins_with("continue"):
		continue_pressed.emit()
	else:
		swap_ad_pressed.emit()

func _on_main_btn() -> void:
	if _won:
		next_pressed.emit()
	else:
		retry_pressed.emit()

func show_pause(on: bool) -> void:
	_pause.visible = on

# Menüdeyken oyun göstergeleri gizli.
func set_play_visible(on: bool) -> void:
	for c: Control in [_title, _progress, _hint, _lives, _pause_btn]:
		c.visible = on
	_streak.visible = on and _streak.count >= GameData.WIN_STREAK_SHOW
	if not on:
		_race_pop.visible = false
		hide_hold()
		hide_banner()
		_intro.visible = false
		_pause.visible = false
		_swap.visible = false

# Swap düğmesi: görünür mü, kalan hak, şu an kullanılabilir mi, ilk tanıtımda zıplasın mı.
func set_swap(shown: bool, count: int, can_use: bool, highlight: bool) -> void:
	_swap.visible = shown
	if _swap.count != count or _swap.active != can_use:
		_swap.count = count
		_swap.active = can_use
		_swap.queue_redraw()
	var want_pulse := shown and can_use and highlight
	if want_pulse and _swap_pulse == null:
		_swap.pivot_offset = Vector2(_swap.size.x / 2.0, _swap.size.x / 2.0)
		_swap_pulse = create_tween().set_loops()
		_swap_pulse.tween_property(_swap, "scale", Vector2(1.12, 1.12), 0.4).set_trans(Tween.TRANS_SINE)
		_swap_pulse.tween_property(_swap, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_SINE)
	elif not want_pulse and _swap_pulse != null:
		_swap_pulse.kill()
		_swap_pulse = null
		_swap.scale = Vector2.ONE

# Continue sonrası canlar (uçan kalp yok, doğrudan).
func set_lives(lives: int) -> void:
	if _fly_tween:
		_fly_tween.kill()
	_fly_heart.visible = false
	_lives.lives = lives
	_lives.queue_redraw()
	_lives.shake()

# Seviye başında canlar dolu.
func reset_lives(max_lives: int) -> void:
	if _fly_tween:
		_fly_tween.kill()
	_fly_heart.visible = false
	_lives.max_lives = max_lives
	_lives.lives = max_lives
	_lives.queue_redraw()

# Pandaya çarpınca: kalp `from`dan (pandanın başı, ekran koordinatı) göstergeye
# uçar, varınca oradaki kalp söner ve gösterge sarsılır.
func lose_life(lives_left: int, from: Vector2) -> void:
	if _fly_tween:
		_fly_tween.kill()
		_lives.lives = lives_left + 1   # önceki uçuş yarıda kaldıysa onun kalbini de düşür
	var target := _lives.get_global_rect().position + _lives.heart_center(lives_left)
	_fly_heart.position = from
	_fly_heart.scale = Vector2(0.6, 0.6)
	_fly_heart.visible = true
	_fly_tween = create_tween()
	_fly_tween.tween_property(_fly_heart, "scale", Vector2(1.5, 1.5), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fly_tween.tween_property(_fly_heart, "position", target, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_fly_tween.parallel().tween_property(_fly_heart, "scale", Vector2.ONE, 0.65)
	_fly_tween.tween_callback(func():
		_fly_heart.visible = false
		_lives.lives = lives_left
		Sfx.play("heart_break", -3.0)
		_lives.shake()
		_lives.queue_redraw())

# Swap dersi açık/kapalı. Karartma Swap düğmesinin hemen altında (düğme parlak kalır).
func set_swap_lesson(on: bool) -> void:
	if on and _lesson_dim == null:
		_lesson_dim = ColorRect.new()
		_lesson_dim.color = Color(0.05, 0.07, 0.14, 0.55)
		_lesson_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lesson_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_lesson_dim)
		_lesson_label = Label.new()
		_lesson_label.text = tr("Apples roll away!") + "\n" + tr("Tap Swap to change it!")
		_lesson_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lesson_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lesson_label.add_theme_font_override("font", _bold)
		_lesson_label.add_theme_font_size_override("font_size", 46)
		_lesson_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
		_lesson_label.add_theme_color_override("font_outline_color", Color(0.17, 0.14, 0.16))
		_lesson_label.add_theme_constant_override("outline_size", 12)
		_lesson_label.anchor_left = 0.0                 # elmanın altı, kirişin üstü (pandayı kapatmaz)
		_lesson_label.anchor_right = 1.0
		_lesson_label.anchor_top = 0.29
		_lesson_label.anchor_bottom = 0.45
		_lesson_label.offset_left = 40.0
		_lesson_label.offset_right = -40.0
		_lesson_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_lesson_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lesson_dim.add_child(_lesson_label)
	if _lesson_dim:
		_lesson_dim.visible = on
		move_child(_lesson_dim, _swap.get_index())

func swap_rect() -> Rect2:
	return _swap.get_global_rect() if _swap.visible else Rect2()

func _show_banner(title: String, col: Color) -> void:
	_banner_title.text = title
	_banner_title.visible = title != ""
	_banner_title.add_theme_color_override("font_color", col)
	_ribbon.queue_redraw()
	_card_panda.set_outfit(GameData.outfit)
	_layout_buttons()
	# üstteki seviye yazısı, kuyruk şeridi ve ipucu kartın (pandanın) arkasından görünmesin
	for c: Control in [_hint, _title, _progress]:
		c.modulate.a = 0.0
	_banner.visible = true
	_banner.modulate.a = 0.0
	create_tween().tween_property(_banner, "modulate:a", 1.0, 0.2)
	_card_box.pivot_offset = _card_box.size / 2.0
	_card_box.scale = Vector2(0.85, 0.85)
	create_tween().tween_property(_card_box, "scale", Vector2.ONE, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if title != "":
		_banner_title.pivot_offset = _banner_title.size / 2.0
		_banner_title.scale = Vector2(0.4, 0.4)
		create_tween().tween_property(_banner_title, "scale", Vector2.ONE, 0.45) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func hide_banner() -> void:
	_banner.visible = false
	for c: Control in [_hint, _title, _progress]:
		c.modulate.a = 1.0

# Seviye başında ortada kısa giriş kartı; yeni yiyecek varsa simgesiyle tanıtılır.
func show_intro(level: int, hint: String, new_kind: int, duration: float) -> void:
	_intro_title.text = tr("LEVEL %d") % level
	_intro_icon.visible = new_kind >= 0
	if new_kind >= 0:
		_intro_icon.kind = new_kind
		_intro_icon.queue_redraw()
	_intro_hint.text = hint
	_intro_hint.visible = hint != ""
	if _intro_tween and _intro_tween.is_valid():
		_intro_tween.kill()
	_intro.visible = true
	_intro.modulate.a = 0.0
	_intro_tween = create_tween()
	_intro_tween.tween_property(_intro, "modulate:a", 1.0, 0.2)
	_intro_tween.tween_interval(duration)
	_intro_tween.tween_property(_intro, "modulate:a", 0.0, 0.3)
	_intro_tween.tween_callback(func(): _intro.visible = false)
