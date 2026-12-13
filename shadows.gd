class_name Shadows

# Yumuşak gölgeler (2026-12-13 kalite paketi): nesneler sahneye "yapıştırılmış" durmasın.
# Yalnız görsel; fiziğe ve oyun kurallarına dokunmaz.

const COL := Color(0.36, 0.20, 0.05, 0.42)
const GROUND_COL := Color(0.12, 0.25, 0.05, 0.2)
const BEAM_TOP := -14.0          # kirişin üst yüzü (kiriş yerel koordinatı; kalınlık 28)

# Kirişin çocuğu (görselinden hemen sonra çizilir): kirişte doğrudan duran yiyeceklerin ve
# pandanın altına temas gölgesi. Işık sol üstten: gölge hafif sağa kayık.
class OnBeam extends Node2D:
	var foods: Node2D

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var beam := get_parent() as Node2D
		for c in foods.get_children():
			if not (c is Food) or not c.get_meta("landed", false) or c.get_meta("gone", false) or c.get_meta("lost", false):
				continue
			var lp: Vector2 = beam.to_local(c.global_position)
			# yalnız kirişin üstünde duranlar (başka yiyeceğin üstündekiler değil)
			if lp.y < BEAM_TOP - c.half_h * 2.0 - 10.0 or lp.y > BEAM_TOP or absf(lp.x) > 285.0:
				continue
			ArtUtil.ellipse(self, Vector2(lp.x + 6.0, BEAM_TOP + 3.0), c.half_w + 13.0, 6.0, 0.0, COL)
		ArtUtil.ellipse(self, Vector2(5.0, BEAM_TOP + 3.0), 40.0, 6.0, 0.0, COL)   # panda

# Arka planın hemen üstünde: kirişin zemine düşen yumuşak gölgesi (eğildikçe kısalır).
class OnGround extends Node2D:
	var beam: Node2D
	var ground_y := 1088.0

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var hw := 290.0 * absf(cos(beam.rotation))
		ArtUtil.ellipse(self, Vector2(beam.position.x + 10.0, ground_y), hw, 16.0, 0.0, GROUND_COL)
