class_name Fx
extends Node2D

# Kısa görsel efektler (2026-12-13 kalite paketi): yiyecek belirirken ışık halkası, kirişe
# konarken yiyeceğin kendi renginde kırıntılar (ağır yiyecekte + çizgi film darbe çizgileri, 2026-12-14;
# eski krem toz "pamuk gibi" duruyordu), düşen / pandaya çarpan yiyecekte "puf" bulutu + yıldızlar.
# Kendi kendine oynar ve biter (queue_free). Fizik ve oyun mantığına dokunmaz.

enum Kind { RING, LAND, PUFF }

const INK := Color(0.17, 0.14, 0.16)
const GRAVITY := 1500.0
const HEAVY_MASS := 1.5         # main.gd'deki "land_heavy" sesiyle aynı eşik
# kırıntı renkleri: Food.paint'teki renklerden
const CRUMBS := {
	Food.Kind.SANDWICH: [Color(0.96, 0.80, 0.52), Color(0.47, 0.78, 0.32), Color(0.92, 0.30, 0.27), Color(1.0, 0.84, 0.32)],
	Food.Kind.CHEESE: [Color(1.0, 0.82, 0.30), Color(0.95, 0.70, 0.20)],
	Food.Kind.TOAST: [Color(0.98, 0.87, 0.62), Color(0.76, 0.49, 0.23)],
	Food.Kind.PIZZA: [Color(1.0, 0.82, 0.36), Color(0.85, 0.25, 0.21), Color(0.84, 0.57, 0.28)],
	Food.Kind.WATERMELON: [Color(0.95, 0.33, 0.36), Color(0.25, 0.62, 0.30), Color(0.95, 0.33, 0.36)],
	Food.Kind.APPLE: [Color(0.90, 0.24, 0.22), Color(0.36, 0.68, 0.30)],
	Food.Kind.COOKIE: [Color(0.94, 0.72, 0.42), Color(0.36, 0.20, 0.12)],
	Food.Kind.PUMPKIN: [Color(0.97, 0.57, 0.17), Color(0.84, 0.40, 0.09), Color(0.56, 0.78, 0.58)],
	Food.Kind.CAKE: [Color(0.98, 0.62, 0.72), Color(0.98, 0.86, 0.60), Color(1.0, 0.98, 0.94)],
}
const STAR_COL := Color(1.0, 0.84, 0.3)

var kind := Kind.RING
var life := 0.3
var width := 40.0        # LAND: yiyeceğin yarı genişliği (kırıntılar iki alt köşesinden çıkar)
var tilt := 0.0          # LAND: yiyeceğin açısı (kirişle birlikte eğik); yerçekimi yine dümdüz aşağı
var crumbs := 3
var cols: Array = []
var heavy := false
var _t := 0.0

static func ring(parent: Node, pos: Vector2) -> void:
	_make(parent, pos, Kind.RING, 0.32, 0.0)

# pos: yiyeceğin tabanının ortası (dünya koordinatı)
static func land(parent: Node, pos: Vector2, food: Food) -> void:
	var f := _make(parent, pos, Kind.LAND, 0.42, food.half_w)
	f.tilt = food.rotation
	f.crumbs = 2 if food.mass < 0.75 else (3 if food.mass < HEAVY_MASS else 5)
	f.cols = CRUMBS.get(food.kind, [Color(0.94, 0.72, 0.42)])
	f.heavy = food.mass >= HEAVY_MASS

static func puff(parent: Node, pos: Vector2) -> void:
	_make(parent, pos, Kind.PUFF, 0.42, 0.0)

static func _make(parent: Node, pos: Vector2, k: Kind, l: float, w: float) -> Fx:
	var f := Fx.new()
	f.kind = k
	f.life = l
	f.width = w
	f.position = pos
	f.z_index = 5
	parent.add_child(f)
	return f

func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k := clampf(_t / life, 0.0, 1.0)
	var out := 1.0 - pow(1.0 - k, 3.0)          # hızlı başlar, yavaşlar
	var a := 1.0 - k
	match kind:
		Kind.RING:
			var r := 34.0 + 30.0 * out
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(1, 1, 1, 0.85 * a), 5.0 * a + 1.0, true)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0 + 0.2)
				draw_line(d * (r + 8.0), d * (r + 8.0 + 12.0 * a), Color(STAR_COL, a), 4.0, true)
		Kind.LAND:
			_crumbs()
			if heavy:
				_impact_lines()
		Kind.PUFF:
			for q in [Vector2(-20, 6), Vector2(0, 14), Vector2(20, 7), Vector2(-9, -6), Vector2(11, -5)]:
				var r := 14.0 * (0.6 + 0.7 * out)
				draw_circle(q * (0.7 + 0.8 * out), r, Color(1, 1, 1, 0.92 * a))
			for i in 3:
				var d := Vector2.from_angle(-PI / 2.0 + (i - 1) * 1.1)
				ArtUtil.star(self, d * (22.0 + 26.0 * out), 8.0 * a + 2.0, Color(STAR_COL, a))

# kırıntılar iki alt köşeden yana-yukarı seker, yerçekimiyle düşer, son %40'ta söner
func _crumbs() -> void:
	var a := clampf(1.0 - maxf(0.0, _t - life * 0.6) / (life * 0.4), 0.0, 1.0)
	for i in crumbs:
		var s := -1.0 if i % 2 == 0 else 1.0
		var j := float(i / 2)
		var v := Vector2(s * (110.0 + 45.0 * j), -(230.0 - 40.0 * j)).rotated(tilt)
		var p := Vector2(s * (width - 6.0), -6.0).rotated(tilt) + v * _t + Vector2(0.0, 0.5 * GRAVITY * _t * _t)
		var r := 7.0 - j * 0.8
		var rot := _t * 14.0 * s + i
		var pts := PackedVector2Array()
		for q in 5:
			pts.append(p + Vector2.from_angle(rot + TAU * q / 5.0) * r * (1.0 if q % 2 == 0 else 0.8))
		var outl := pts.duplicate()
		outl.append(pts[0])
		draw_colored_polygon(pts, Color(cols[i % cols.size()], a))
		draw_polyline(outl, Color(INK, a), 2.0, true)

# ağır yiyecek: iki alt köşeden dışarı-yukarı üçer kısa koyu çizgi (0,2 sn)
func _impact_lines() -> void:
	var k := clampf(_t / 0.2, 0.0, 1.0)
	if k >= 1.0:
		return
	for s in [-1.0, 1.0]:
		var c := Vector2(s * (width + 4.0), -4.0).rotated(tilt)
		for ang in [0.25, 0.75, 1.2]:
			var d := Vector2(s * cos(ang), -sin(ang)).rotated(tilt)
			var r0 := 6.0 + 22.0 * k
			var ln := 16.0 * (1.0 - k) + 2.0
			draw_line(c + d * r0, c + d * (r0 + ln), INK, 4.5, true)
