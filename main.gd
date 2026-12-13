extends Node2D

# --- Faz 1: fizik prototipi, seviyeli ---
# Her seviyede sıralı bir yiyecek listesi var (levels.gd). Hepsi kirişin
# üstünde dururken kiriş HOLD_SECONDS boyunca devrilmezse seviye biter.
# Kiriş çok eğilirse ya da panda MAX_PANDA_HITS kez vurulursa seviye tekrar.
# Aşağıdaki sabitler asıl ayar düğmeleri — oyna, sayıları değiştir, tekrar dene.
# (angular_damp ve mass, Beam node'unun Inspector'ında / main.tscn'de de var.)
#
# PC kısayolları: N = sonraki seviye, B = önceki seviye, R = seviyeyi yeniden başlat
#
# Açılışta ana menü (menu_ui.gd): kamera pandaya yaklaşır, PLAY'e basınca geri
# çekilip seviye başlar. İlk açılışta menü atlanır, oyuncu doğrudan 1. seviyeye girer.
# Kalıcı durum (seviye, Swap, bambu, aksesuar, tema, günlük seri) GameData'da.

# true: yiyecek tepede bekler, parmağın olduğu yere gelir, bırakınca düşer.
# false: eski mod — yiyecek hemen düşmeye başlar, basılı tutarak yönlendirilir.
const HOVER_DROP := true

const TILT_LIMIT_DEG := 33.0     # bu açıyı geçince oyun biter
# İlk seviyelerde görünmez yardım: kirişi düz konuma çeken hafif bir yay (tork / rad).
# Yük pivotun üstünde olduğu için kiriş kendiliğinden düzelmez; yay iki tarafa eşit koyanı
# ödüllendirir, hep aynı tarafa koyan yine devirir. Panda Yarışı açılana dek azalarak söner.
const BEAM_ASSIST := 300000.0
const BEAM_ASSIST_MAX_DEG := 15.0   # yay bu eğimden sonra güçlenmez: büyük eğimde kiriş doğal davranır
# 1..20. seviye; sonrası 0. Karpuzun geldiği 6–7'de tam güç, sonra yavaş söner. Eskiden 5'ten
# itibaren azalıp 12'de birden 0'a iniyordu: 6'da karpuzla birlikte yardım da azalıyordu (geçen %73)
# ve 12 en büyük duvardı (geçen %53, geçene kadar 11,8 kayıp; 31 Ekim–9 Kasım yeni oyuncular)
const BEAM_ASSIST_BY_LEVEL := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.8, 0.7, 0.6, 0.5, 0.45, 0.4,
	0.35, 0.3, 0.25, 0.2, 0.15, 0.1, 0.05]
# Kayıp sonrası destek (2026-11-19, Cozy'den): aynı seviyede üst üste her kayıpta tahta yayı biraz
# güçlenir (+LOSS_ASSIST_STEP), 5. kayıpta en çok; seviye kazanılınca ya da değişince sıfırlanır.
# 20'den sonraki seviyelerde de çalışır (orada normal yardım yok). Kaybetme açısına dokunulmaz.
# L12 dışındaki ağır seviyeler: L10 9,1, L13 12,9 kayıp / galibiyet (1–19 Kasım).
const LOSS_ASSIST_STEP := 0.12
const LOSS_ASSIST_MAX := 5
const HOLD_SECONDS := 3.0        # son yiyecekten sonra dengede tutma süresi
const HOVER_Y := 340.0           # yiyeceğin bekleme yüksekliği (HOVER_DROP); en yüksek yığın bile ~730'u geçmiyor
const DROP_START_SPEED := 300.0  # bırakınca ilk düşüş hızı (px/sn)
const DROP_ACCEL := 2500.0       # düşerken hızlanma (px/sn²)
const DROP_MAX_SPEED := 1300.0
const FALL_SPEED := 260.0        # eski mod: yiyeceğin düz iniş hızı (px/sn)
const MAX_LANE_OFFSET := 240.0   # pivot'a göre gidebileceği en uzak nokta (kiriş ucundan pay bırakır)
const STEER_SPEED := 240.0       # eski mod: basılı tutunca yatay kayma hızı (px/sn)
const STEER_LOCK_DISTANCE := 160.0  # eski mod: altında bu kadar yakın bir şey varsa yön artık kilitli
const SPAWN_DELAY := 0.55        # bir yiyecek yerleşince sıradakinin gecikmesi
const PANDA_HIT_HALF_WIDTH := 34.0  # pandanın yarı genişliği (beam_panda.gd gövdesi ±34)
const MAX_PANDA_HITS := 2        # bu kadar vuruşta oyun biter
const TILT_WARN_DEG := 22.0      # bu açıdan sonra kiriş kızarıp yanıp söner (limit TILT_LIMIT_DEG)
const INTRO_SECONDS := 1.0       # yeni seviye giriş kartı; ilk yiyecek bundan sonra gelir
const DEV_LONG_PRESS_MS := 600   # test sürümü: seviye başlığına uzun basış = önceki seviye
const SWAP_UNLOCK_LEVEL := 5     # Swap yardımcısı bu seviyeden itibaren (önce temel mekanik öğrenilsin)
const TUTORIAL_OFFSET := 150.0   # tutorial elinin gösterdiği bırakma yeri (pivot'un solu)
const TUTORIAL_DELAY := 0.6      # yiyecek bu kadar dokunulmadan bekleyince el çıkar
const COACH_TOLERANCE := 30.0    # 1. seviye hedefi: yiyecek hedefe bu kadar yakınsa halka yeşil
const COACH_BALANCED := 20.0     # hesaplanan yer pivota bu kadar yakınsa denge var sayılır (sıradaki sola)
const COACH_TILT_GAIN := 6.0     # hedef: kirişin her 1° eğimi için bu kadar px karşı tarafa
const COACH_SPIN_GAIN := 60.0    # hedef: kirişin dönme hızına (rad/sn) karşı düzeltme
const COACH_PANDA_CLEAR := 110.0 # hedef pandaya bu kadar yakın olmaz (biraz şaşan bile pandaya değmesin)
const COACH_MAX_OFFSET := 200.0  # hedef kiriş ucuna bu kadar yaklaşabilir
const COACH_SMOOTH := 6.0        # halkanın yeni hedefe kayma hızı
const COACH_TIP_DEG := 4.0       # 1. seviye: kiriş bu kadar eğilince panda "Balance it!" der
const COACH_TIP_OFF_DEG := 2.0   # ... bu açının altına düzelince susar
const PANDA_TIP_LEVEL := 2       # "Not on the panda!" uyarısının öğretildiği seviye
# 1. seviyede panda vuruşu can götürmez: yiyecek kaybolur, panda irkilir, "Not on the panda!" çıkar.
# 1. seviye kayıplarının %39'u pandaydı; yeni oyuncu kuralı öğrenmeden kaybetmesin.
const SOFT_PANDA_LEVEL := 1
const SOFT_TIP_SECONDS := 2.5
# Numaralar (2026-12-12): oyuncu kaybedince nedenine göre bir ipucu; ilk karpuz ve elmalarda
# doğru yeri gösteren halka + pandanın baloncuğu. Sorunu değil çözümü öğretir.
const HEAVY_MASS := 1.2           # bu ağırlık ve üstü "ağır" (karpuz 1,5, balkabağı 1,2)
const HEAVY_NEAR := 130.0         # ağır yiyecek pandaya bu kadar yakınsa sorun değil
const HEAVY_RING_MAX := 150.0     # karpuz halkası pandadan en fazla bu kadar uzakta
const TRICK_RINGS := 2            # halka her numarada ilk bu kadar yiyecekte gösterilir
const TRICK_TIP_MAX := 3          # kayıp kartında aynı ipucu en fazla bu kadar kez
const APPLE_SCAN_RANGE := 250.0   # elma yeri aranan kiriş aralığı (pivot ±)
const APPLE_SCAN_STEP := 8.0
const APPLE_SCAN_EVERY := 0.25    # yığın oturdukça yer yeniden aranır (sn)
const APPLE_WALL_PROBE := 7.0     # elma bu kadar yana kayınca bir şeye değiyorsa o tarafta "duvar" var
const APPLE_BUBBLE_MAX := 3       # elma düşünce çıkan "boşluk dene" baloncuğu en fazla bu kadar kez
const TRICK_TIPS := {
	"heavy": "Tip: Heavy snacks go close to the panda — less tipping!",
	"apple": "Tip: Drop apples in a gap between snacks — they stay put!",
	"sides": "Tip: Balance as you go — left, right, left!",
	"aim": "Tip: Red line = it lands on the panda. Move it first!",
}
const FREE_CONTINUE_MAX_LEVEL := 10  # bu seviyeye dek Continue reklamsız (deneme başına 1): oyuncuların
									 # çoğu ilk seviyelerde bir kayıptan hemen sonra bırakıyordu. 8'di; 2026-11-22:
									 # reklamlar L8 hedefiyle çakışmasın → L8 hedef, L11 ödüllü Continue, L13 ilk geçiş reklamı
const REVIEW_MIN_LEVEL := 8      # değerlendirme penceresi en erken bu seviyenin kazanılmasında
# İlk kez kazanılınca "level_N_complete": Google Ads'in hedefi (kurulum yerine oyunu anlayıp
# oynayan oyuncu; olay adıyla aktarılır). 8 daha güçlü sinyal: L8'e varanların %44'ü ertesi gün
# dönüyor, L4–7'de kalanların %3–12'si (L5'i ise yeni oyuncuların ~üçte biri ilk gün bitiriyor)
const GOAL_LEVELS := [5, 8]
const REMIND_ASK_LEVEL := 2      # bu seviye kazanılınca "Next"ten önce bildirim izni sorulur (hediye
								 # paneline yeni oyuncu pek uğramıyordu: izin sorulan %5'ti). 3'teydi:
								 # %82 evet ama oyuncuların yarısı 3'e gelmeden gidiyordu
# Kazanma kartındaki "sıradaki yenilik" satırı için yiyecek adları (çevrilir)
const FOOD_NAMES := {Levels.C: "Cheese", Levels.T: "Toast", Levels.P: "Pizza", Levels.W: "Watermelon", Levels.A: "Apple",
	Levels.K: "Cookie", Levels.PU: "Pumpkin", Levels.CK: "Cake"}
const CONTINUE_MAX_DEG := 18.0   # geri sarınca kiriş en çok bu eğimde, oyuncu yiyeceği koyana dek sabit
const MENU_ZOOM := 2.0           # menüde kamera pandaya bu kadar yaklaşır
const CAMERA_SECONDS := 0.6      # menü <-> oyun kamera geçişi
# Oyun kamerası ekran oranına göre yaklaşır: uzun telefonlarda fazla yükseklik eskiden
# alttaki çime gidiyordu (20:9'da ekranın ~%34'ü). Fizik/boyutlar aynı, yalnız görüntü büyür.
const PLAY_MAX_ZOOM := 1.15      # genişlik sınırı: çubuk (±280) ekranın ~%90'ı
const PLAY_MIN_ZOOM := 0.85      # çok kısa/geniş ekranlarda (tablet) gerekirse uzaklaşabilir
const PLAY_TOP := 205.0          # ekran y: üst göstergelerin (başlık, ilerleme, ipucu) altı
const PLAY_BOTTOM := 230.0       # ekranın altından: canlar ve Swap düğmesinin üstü
const FOOD_TOP := 50.0           # bekleyen yiyeceğin merkezinden üst kenarına (+ pay)

enum Phase { MENU, PLAYING, HOLDING, WON, LOST }

@onready var pivot: StaticBody2D = $Pivot
@onready var beam: RigidBody2D = $Beam
@onready var panda: Node2D = $Beam/Panda
@onready var panda_zone: Area2D = $Beam/PandaZone
@onready var food_container: Node2D = $FoodContainer
@onready var beam_visual: CanvasItem = $Beam/Visual
@onready var backdrop: BambooBackdrop = $Background
var hud: LevelHud
var menu: MenuUi
var cam: Camera2D

var level := 1
var phase := Phase.PLAYING
var panda_hits := 0
var current_food: Food = null
var _level_data: Dictionary
var _seq_index := 0
var _rng := RandomNumberGenerator.new()
var _spawn_wait := 0.0
var _hold_left := 0.0
var _dropping := false
var _drop_speed := 0.0
var _active_touch_index := -1  # -1 = şu an hiçbir parmak aktif değil
var _holding := false
var _touch_x := 0.0
var _guide: DropGuide
var _t := 0.0
var _dev_touch_index := -1       # test sürümü kısayolu için başlığa basan parmak
var _dev_press_msec := 0
var _swap_used := false          # bu seviyede kullanıldı mı (seviye başına 1)
var _swap_hint := false          # Swap'ı varken kullanmadan kaybetti: düğme tekrar denemede parlasın
var _swap_pressing := false      # Swap düğmesine basıldı, bırakılması bekleniyor
var _drops := 0                  # bu seviyede kirişten düşen yiyecek (No drops ödülü)
var _reward := 0                 # son kazanılan bambu (x2 için)
var _doubled := false
var _offer_logged := ""          # analitik: bu kartta loglanan teklif ("x2_bamboo" / "swap:0" = reklam hazır değildi)
var _first_menu := true          # günlük ödül penceresi yalnız ilk menü açılışında kendiliğinden
var _cam_tween: Tween
var _level_msec := 0             # analitik: seviyenin başladığı an (süre)
var _tutorial: TutorialHand
var _tutorial_logged := false    # analitik: tutorial_begin oturumda bir kez
var _tutorial_idle := 0.0        # yiyecek kaç sn'dir dokunulmadan bekliyor
var _swap_lesson := false        # Swap dersi açık: oyuncunun önüne 2. kez elma geldi, yalnız Swap'a basılabilir
var _swap_hand: TutorialHand
var _panda_tip: PandaTip
var _panda_tip_on := false       # uyarı şu an görünüyor (panda da endişelenir)
var _panda_tip_logged := false   # analitik: panda_tip_shown oturumda bir kez
var _soft_tip_t := 0.0           # 1. seviye: pandaya düşen yiyecekten sonra uyarının kalan süresi
var _continue_used := false      # bu denemede Continue kullanıldı mı (deneme başına 1)
var _offer_free := false         # kartta gösterilen Continue reklamsız mı (_lose_offer)
var _lose_cause := ""            # "tilt" | "panda"
var _fail_streak := 0            # bu seviyede üst üste kayıp (tahta desteği, en çok LOSS_ASSIST_MAX)
var _fail_level := 0
var _streak_lost := 0            # bu kayıpla sıfırlanan galibiyet serisi (Continue geri verir)
var _golden := {}                # Panda Yarışı: altın bambulu yiyeceklerin sıra no'ları (seq -> true)
var _race_pop := {}              # "Next"e basınca açılacak yarış kartı (level_hud.show_race); {} = yok
var _snap := {}                  # son yiyecek bırakılmadan hemen önceki alan (devrilince geri sarmak için)
var _review: ReviewPrompt
var _reminders: Reminders
var _remind_asked := false       # oturumda bir kez
var _beam_held := false          # Continue sonrası kiriş, sıradaki yiyecek değene kadar sabit
var _drop_target: DropTarget
var _coach_x := 0.0              # 1. seviye hedef halkasının (yumuşatılmış) dünya x'i
var _coach_food_id := 0          # halkanın ait olduğu yiyecek (yenisinde halka atlar)
var _balance_tip: PandaTip       # 1. seviye: kiriş eğikken pandanın "Balance it!" baloncuğu
var _balance_tip_on := false
var _ring_kind := ""              # "" | "heavy" | "apple": bu yiyecekte numara halkası var
var _ring_food_id := 0
var _apple_spot := {}             # {"x": dünya x, "score": 0 açık yer / 1 bir yiyeceğin yanı / 2 iki yiyecek arası}
var _apple_scan_t := 0.0
var _apples_lost := 0             # bu denemede kirişten düşen elma
var _trick_tip: PandaTip          # numara baloncuğu (halka varken ve elma düşünce)
var _trick_tip_t := 0.0
var _trick_tip_text := ""
var _apple_bubble_logged := false

# Bekleyen yiyeceğin nereye ineceğini gösteren kesikli çizgi; pandaya
# denk geliyorsa kırmızı olur.
class DropGuide extends Node2D:
	var active := false
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var danger := false
	var emphasis := false   # 2. seviye uyarısı: kırmızı çizgi nabız gibi atar, ucunda çarpı
	var _t := 0.0

	func _process(delta: float) -> void:
		if emphasis and active:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		if not active:
			return
		# açık zeminde okunsun diye koyu (pandaya denk geliyorsa kırmızı)
		var col := Color(0.9, 0.2, 0.18, 0.9) if danger else Color(0.18, 0.26, 0.18, 0.45)
		if emphasis and danger:
			var w := 4.0 + 2.5 * (0.5 + 0.5 * sin(_t * 9.0))
			col = Color(0.95, 0.16, 0.14)
			draw_dashed_line(from, to, col, w, 14.0)
			for d in [Vector2(1, 1), Vector2(1, -1)]:   # ucunda çarpı
				draw_line(to - d * 13.0, to + d * 13.0, Color.WHITE, w + 5.0)
			for d in [Vector2(1, 1), Vector2(1, -1)]:
				draw_line(to - d * 12.0, to + d * 12.0, col, w + 1.0)
			return
		draw_dashed_line(from, to, col, 3.0, 12.0)
		draw_line(to + Vector2(-16, 0), to + Vector2(16, 0), col, 3.0)

# 1. seviye koçu: kirişi dengeleyecek bırakma yerinde nabız gibi atan halka ve
# üstünde aşağıyı gösteren oklar. Yiyecek hedefin üstüne gelince yeşile döner.
class DropTarget extends Node2D:
	var active := false
	var at := Vector2.ZERO   # hedefte bırakılan yiyeceğin ineceği nokta (alt kenarı)
	var good := false
	var _t := 0.0

	func _process(delta: float) -> void:
		if active:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		if not active:
			return
		var ink := Color(0.17, 0.14, 0.16, 0.55)
		var col := Color(0.35, 0.82, 0.35) if good else Color(1.0, 0.98, 0.92)
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		var r := 36.0 + 5.0 * pulse
		draw_set_transform(at, 0.0, Vector2(1.0, 0.38))   # kirişin üstünde yassı halka
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, ink, 10.0, true)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, col, 5.5, true)
		draw_set_transform(Vector2.ZERO)
		for i in 2:
			var c := Vector2(at.x, at.y - 40.0 - 9.0 * pulse - i * 22.0)
			var v := PackedVector2Array([c + Vector2(-15, -9), c + Vector2(0, 5), c + Vector2(15, -9)])
			draw_polyline(v, ink, 10.0, true)
			draw_polyline(v, col, 5.5, true)

func _ready() -> void:
	_guide = DropGuide.new()
	add_child(_guide)
	move_child(_guide, food_container.get_index())   # yiyeceklerin altında çizilsin
	_drop_target = DropTarget.new()
	add_child(_drop_target)
	move_child(_drop_target, food_container.get_index())
	# gölgeler: kirişte temas gölgesi (görselinin hemen üstünde), zeminde kiriş gölgesi
	var on_beam := Shadows.OnBeam.new()
	on_beam.foods = food_container
	beam.add_child(on_beam)
	beam.move_child(on_beam, beam_visual.get_index() + 1)
	var on_ground := Shadows.OnGround.new()
	on_ground.beam = beam
	add_child(on_ground)
	move_child(on_ground, backdrop.get_index() + 1)
	hud = LevelHud.new()
	$UI.add_child(hud)
	_tutorial = TutorialHand.new()
	$UI.add_child(_tutorial)
	_swap_hand = TutorialHand.new()
	$UI.add_child(_swap_hand)
	_panda_tip = PandaTip.new()
	$UI.add_child(_panda_tip)
	_balance_tip = PandaTip.new()
	_balance_tip.text = "Balance it!"
	_balance_tip.color = PandaTip.GREEN
	$UI.add_child(_balance_tip)
	_trick_tip = PandaTip.new()
	_trick_tip.color = PandaTip.GREEN
	$UI.add_child(_trick_tip)
	_review = ReviewPrompt.new()
	add_child(_review)
	hud.next_pressed.connect(_on_next)
	hud.race_continue.connect(_on_next)
	hud.retry_pressed.connect(func():
		if not Ads.busy():
			_start_level(level, true))
	hud.home_pressed.connect(func():
		if not Ads.busy():
			_go_home())
	hud.double_pressed.connect(_on_ad_double)
	hud.swap_ad_pressed.connect(_on_ad_swap)
	hud.continue_pressed.connect(_on_continue)
	hud.pause_pressed.connect(_pause)
	hud.resume_pressed.connect(_resume)
	menu = MenuUi.new()
	$UI.add_child(menu)
	_reminders = Reminders.new()   # günlük hediye / Panda Yarışı hatırlatması (yerel bildirim)
	add_child(_reminders)
	menu.reminders = _reminders
	hud.reminder_answer.connect(_on_reminder_answer)
	menu.play_pressed.connect(_on_play)
	menu.outfit_preview.connect(func(o: Dictionary): panda.set_outfit(o))
	menu.theme_picked.connect(func(t: String): backdrop.set_mood(t))
	Ads.rewarded_changed.connect(_refresh_ad_offer)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	backdrop.set_mood(GameData.theme)
	panda.set_outfit(GameData.outfit)
	if GameData.is_new:
		# ilk açılış: menü yok, oyuncu hemen oynayarak öğrensin
		menu.visible = false
		_set_camera(false, true)
		_start_level(1)
	else:
		_enter_menu(true)

# Yerleşmiş bir parça sonradan eğimle kayıp pandaya ulaştıysa: yukarıdan
# düşmüş gibi aynı _panda_hit sonucu (yaralanma görseli / 2. vuruşta bitiş).
# Alan sadece ucuz bir ön eleme; asıl kural inişteki ve kılavuz çizgideki ile
# aynı (_lands_on_panda) — pandanın hemen yanına konan parça sayılmaz,
# yığının üstündeki parça da sayılmaz.
func _check_panda_zone() -> void:
	for body in panda_zone.get_overlapping_bodies():
		if body is Food and body.get_meta("landed", false) and not body.get_meta("gone", false):
			if _lands_on_panda(body, body.global_transform):
				_panda_hit(body)
				if phase == Phase.LOST:
					return

# --- seviye akışı ---

# retry = aynı seviyeyi tekrar deniyor (kısa giriş kartı, yeni yiyecek tanıtımı yok)
func _start_level(n: int, retry: bool = false) -> void:
	level = maxi(n, 1)
	GameData.set_level(level)
	_level_data = Levels.get_level(level)
	_level_msec = Time.get_ticks_msec()
	Analytics.log_event("level_start", {"level": level, "retry": 1 if retry else 0, "assist": _fail_streak})
	_rng.seed = level * 104729   # kirişten düşen yiyeceğin yedeği de her denemede aynı gelsin
	Race.ensure_started()
	_golden = {}
	if Race.active():
		for i in Race.golden_seqs(level, _level_data["foods"].size()):
			_golden[i] = true
	_seq_index = 0
	phase = Phase.PLAYING
	panda_hits = 0
	_soft_tip_t = 0.0
	_apples_lost = 0
	_trick_tip_t = 0.0
	_ring_kind = ""
	_ring_food_id = 0
	_apple_bubble_logged = false
	_drops = 0
	_doubled = false
	_swap_used = false
	_continue_used = false
	_snap = {}
	if not retry:
		_swap_hint = false
	if level != _fail_level:              # başka seviye: kayıp desteği sıfırdan
		_fail_level = level
		_fail_streak = 0
	_swap_pressing = false
	hud.set_play_visible(true)
	_reset_field()
	hud.setup_level(level, _level_data["foods"], _level_data["hint"], _golden.keys())
	hud.reset_lives(MAX_PANDA_HITS)
	_streak_lost = 0
	_race_pop = {}
	hud.set_win_streak(GameData.win_streak, false)
	var intro: float = 0.35 if retry else INTRO_SECONDS
	if not retry:
		Sfx.play("level_start", -4.0)
	hud.show_intro(level, "" if retry else _level_data["hint"], -1 if retry else Levels.new_kind(level), intro)
	_spawn_wait = intro + 0.25

# Kirişi ve pandayı sıfırla, eski yiyecekleri kaldır (yeni seviye ve menüye dönüş).
func _reset_field() -> void:
	if _trick_tip:
		_end_trick_hints()
	if _swap_lesson:
		_end_swap_lesson(false)
	_release_beam()
	panda.reset()
	current_food = null
	_dropping = false
	_holding = false
	_active_touch_index = -1
	_set_guide(false)
	beam_visual.modulate = Color.WHITE
	# remove_child: queue_free'lenen eski yiyecekler kare sonuna kadar çocuk olarak
	# kalıp yeni seviyenin ilk karesinde "yerleşmiş" sayılabiliyordu.
	for c in food_container.get_children():
		food_container.remove_child(c)
		c.queue_free()

	# Not: beam.rotation/.position gibi doğrudan atamalar RigidBody2D'de tutmuyor
	# — bir sonraki fizik adımında motor eski durumu geri yazıyor. Gerçek reset
	# için PhysicsServer2D üzerinden durumu doğrudan yazmak gerekiyor.
	var rid := beam.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, pivot.position))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)

# --- menü, kamera, duraklatma ---

# instant: açılışta kamera zaten menü konumunda başlar.
func _enter_menu(instant: bool) -> void:
	phase = Phase.MENU
	get_tree().paused = false
	hud.set_play_visible(false)
	_reset_field()
	panda.set_watch(0.0, false)
	_set_camera(true, instant)
	menu.open(_first_menu)
	_first_menu = false

func _on_play() -> void:
	if phase != Phase.MENU or (_cam_tween and _cam_tween.is_running()):
		return
	menu.close()
	_set_camera(false, false)
	_cam_tween.tween_callback(func(): _start_level(GameData.level))

func _go_home() -> void:
	_enter_menu(false)

func _pause() -> void:
	if (phase != Phase.PLAYING and phase != Phase.HOLDING) or Ads.busy():
		return
	_holding = false
	_active_touch_index = -1
	_swap_pressing = false
	get_tree().paused = true
	hud.show_pause(true)

func _resume() -> void:
	get_tree().paused = false
	hud.show_pause(false)

# Menüde kamera pandanın yüzüne yaklaşır (panda menünün vitrini). Oyunda bekleyen
# yiyecekten çubuğa kadarki şerit, üst göstergelerle alttaki canlar/Swap arasına
# ortalanır ve sığdığı kadar (en çok PLAY_MAX_ZOOM) büyütülür. Dokunuşlar
# _world_x ile dünya koordinatına çevrilir.
func _set_camera(menu_view: bool, instant: bool) -> void:
	var vs := get_viewport_rect().size
	var top := PLAY_TOP + hud.top_inset
	var bottom := vs.y - PLAY_BOTTOM
	var span := pivot.position.y - (HOVER_Y - FOOD_TOP)
	var z := clampf((bottom - top) / span, PLAY_MIN_ZOOM, PLAY_MAX_ZOOM)
	var band_top := top + (bottom - top - span * z) / 2.0   # şeridin üstünün ekrandaki yeri
	var pos := Vector2(pivot.position.x, HOVER_Y - FOOD_TOP - (band_top - vs.y / 2.0) / z)
	if menu_view:
		z = MENU_ZOOM
		var head_y := pivot.position.y + panda.position.y - 68.0
		pos = Vector2(pivot.position.x, head_y + 0.1 * vs.y / z)   # yüz ekranın %40'ında
	if _cam_tween:
		_cam_tween.kill()
	if instant:
		cam.position = pos
		cam.zoom = Vector2(z, z)
		return
	_cam_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(cam, "position", pos, CAMERA_SECONDS)
	_cam_tween.tween_property(cam, "zoom", Vector2(z, z), CAMERA_SECONDS)
	_cam_tween.chain()

# Android geri tuşu: panel -> kapat, oyun -> duraklat, duraklatılmış -> devam,
# kart -> menü, menü -> arka plana.
func _notification(what: int) -> void:
	# Analitik: bölümün ortasında arka plana geçti (ilk bölümlerde çok oyuncu yarıda bırakıyordu;
	# nerede ve ne zaman olduğunu görmek için): geçen sn, konan yiyecek, kiriş eğimi
	if what == NOTIFICATION_APPLICATION_PAUSED and (phase == Phase.PLAYING or phase == Phase.HOLDING):
		Analytics.log_event("level_background", {"level": level, "seconds": _level_seconds(),
			"placed": _seq_index, "tilt": roundi(rad_to_deg(absf(_beam_angle()))), "panda_hits": panda_hits})
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if phase == Phase.MENU:
		if not menu.back():
			_to_background()
	elif get_tree().paused:
		_resume()
	elif phase == Phase.PLAYING or phase == Phase.HOLDING:
		_pause()
	elif not Ads.busy():
		_go_home()

# Menüde geri tuşu oyunu kapatmaz, arka plana gönderir (Android'in ana ekran tuşu gibi):
# quit() ile kapanırken Godot'un çizim iş parçacığı yok edilmiş bir kilide dokunup
# çöküyordu (Play'de recursive_mutex::lock SIGABRT). Dönüşte oyun olduğu yerden açılır.
func _to_background() -> void:
	if not Engine.has_singleton("AndroidRuntime"):
		get_tree().quit()
		return
	var runtime = Engine.get_singleton("AndroidRuntime")
	var activity = runtime.getActivity()
	activity.runOnUiThread(runtime.createRunnableFromGodotCallable(func(): activity.moveTaskToBack(true)))

func _target() -> int:
	return _level_data["foods"].size()

# Kirişin üstünde duran (yerleşmiş, pandaya çarpıp kaybolmamış, kirişten
# düşmemiş) yiyecek sayısı — seviye hedefi buna bakar.
func _placed_count() -> int:
	var n := 0
	for f in food_container.get_children():
		if f is Food and f.get_meta("landed", false) and not f.get_meta("gone", false) and not f.get_meta("lost", false):
			n += 1
	return n

# Kirişin açısı fizik motorundan okunur: seviye başında PhysicsServer2D ile
# sıfırlanan kiriş, düğümde (beam.rotation) ancak sonraki fizik adımında
# güncelleniyordu — kazandıktan sonra devrilen kirişle yeni seviye ilk karede
# "Out of balance!" ile bitiyordu.
func _beam_angle() -> float:
	var xf: Transform2D = PhysicsServer2D.body_get_state(beam.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM)
	return xf.get_rotation()

func _process(delta: float) -> void:
	if phase == Phase.MENU:
		return
	var deg := rad_to_deg(_beam_angle())
	_t += delta
	hud.set_swap(level >= SWAP_UNLOCK_LEVEL and (phase == Phase.PLAYING or phase == Phase.HOLDING),
		GameData.swaps, _can_swap(), (level == SWAP_UNLOCK_LEVEL or _swap_hint or _swap_lesson) and not _swap_used)
	if _swap_lesson:
		if _can_swap():
			_swap_hand.tap(hud.swap_rect().get_center() + Vector2(6, 24))
		else:                            # seviye bitti/kaybedildi: ders sonraki elmaya kalır
			_end_swap_lesson(false)

	if phase == Phase.WON or phase == Phase.LOST:
		return

	if abs(deg) >= TILT_LIMIT_DEG:
		_lose("Out of balance!", "tilt")
		return
	_update_tilt_warning(absf(deg))
	# panda bekleyen/düşen yiyeceği gözüyle izler, kiriş tehlikedeyse endişelenir
	var look_x := 0.0
	if current_food != null:
		look_x = current_food.global_position.x - panda.global_position.x
	panda.set_watch(look_x, absf(deg) >= TILT_WARN_DEG or _panda_tip_on)
	panda.set_balance(deg_to_rad(deg))
	hud.set_queue(_queue_preview())

	_update_food(delta)
	_update_tutorial(delta)
	_soft_tip_t = maxf(0.0, _soft_tip_t - delta)
	_update_panda_tip()
	_update_balance_tip()
	_update_trick_tip(delta)
	if phase == Phase.LOST:   # iniş pandaya ikinci vuruş olduysa
		return
	_mark_lost_foods()
	_check_panda_zone()
	if phase == Phase.LOST:
		return
	var placed := _placed_count()
	hud.set_progress(mini(placed, _target()))

	if current_food == null:
		if placed >= _target():
			if phase != Phase.HOLDING:
				phase = Phase.HOLDING
				_hold_left = HOLD_SECONDS
			_hold_left -= delta
			hud.show_hold(maxi(1, ceili(_hold_left)))
			if _hold_left <= 0.0:
				_win()
		else:
			if phase == Phase.HOLDING:
				# beklerken bir yiyecek düştü ya da pandaya kaydı -> yerine yenisi gelir
				phase = Phase.PLAYING
				hud.hide_hold()
				_spawn_wait = SPAWN_DELAY
			_spawn_wait -= delta
			if _spawn_wait <= 0.0:
				_spawn_food()

	# ekrandan çıkan yiyecekleri temizle
	var bottom := get_viewport_rect().size.y + 200.0
	for f in food_container.get_children():
		if f.global_position.y > bottom:
			f.queue_free()
		elif f is Food and f.get_meta("lost", false) and not f.get_meta("puffed", false) \
				and f.global_position.y > backdrop.ground_y(f.global_position.x) + 6.0:
			# kirişten düşen yiyecek çimene "puf" diye düşer ve kaybolur
			f.set_meta("puffed", true)
			Fx.puff(self, f.global_position)
			var fade := create_tween()
			fade.tween_property(f, "modulate:a", 0.0, 0.12)
			fade.tween_callback(f.queue_free)

func _mark_lost_foods() -> void:
	# Kirişin ucundan düşen yiyecek artık sayılmaz (yerine yenisi gelir).
	for f in food_container.get_children():
		if f is Food and f.get_meta("landed", false) and not f.get_meta("lost", false):
			var local := beam.to_local(f.global_position)
			if local.y > 30.0 or absf(local.x) > 320.0:
				f.set_meta("lost", true)
				f.angular_velocity += signf(local.x if local.x != 0.0 else 1.0) * 5.0   # dönerek düşer
				_drops += 1
				if f.kind == Food.Kind.APPLE:
					_on_apple_lost()
				Sfx.play("fall_off", -4.0, 1.0, 0.08)

func _win() -> void:
	phase = Phase.WON
	_end_trick_hints()
	if level == PANDA_TIP_LEVEL:
		GameData.complete_panda_tip()
	_swap_hint = false
	_set_guide(false)
	var had_sunset := GameData.sunset_unlocked()
	var first_clear := level == GameData.best_level     # bu seviye ilk kez geçiliyor
	GameData.set_level(level + 1)
	GameData.add_win()
	var stacked := 0
	for f in food_container.get_children():
		if f is Food and f.get_meta("landed", false) and not f.get_meta("gone", false) and not f.get_meta("lost", false):
			stacked += 1
	GameData.record_win(stacked, panda_hits == 0 and _drops == 0)
	var rewards := GameData.level_rewards(Levels.is_peak(level), panda_hits, _drops)
	if level % GameData.CHAPTER_SIZE == 0:
		rewards.append(["Chapter chest", GameData.CHAPTER_CHEST])
		Analytics.log_event("chapter_complete", {"chapter": level / GameData.CHAPTER_SIZE})
	var streak_bonus := GameData.win_streak_bonus(GameData.win_streak)
	if streak_bonus > 0:
		rewards.append([tr("Win streak x%d") % GameData.win_streak, streak_bonus])
	# Panda Yarışı: yerinde duran altın bambular x seri çarpanı (yalnız kazanınca)
	var race := {}
	var race_opened := false
	if Race.active():
		var golden := 0
		for f in food_container.get_children():
			if f is Food and f.golden and f.get_meta("landed", false) and not f.get_meta("gone", false) and not f.get_meta("lost", false):
				golden += 1
		var mult := Race.multiplier(GameData.race_streak)
		var before := Race.standings()
		race = {"golden": golden, "mult": mult, "points": golden * mult, "old_rank": Race.rank()}
		if race["points"] > 0:
			GameData.add_race_points(race["points"])
		race["rank"] = Race.rank()
		if race["rank"] < race["old_rank"]:
			_race_pop = _rank_up_pop(before, Race.standings(), race)
	elif Race.ensure_started():
		race_opened = true   # 4. seviye: yarış şimdi açıldı
		var rows := Race.standings()
		_race_pop = {"title": "Panda Race!", "sub": "Beat the animals in 3 days!",
			"msg": "Win levels with golden bamboo.\nWin streaks multiply it!", "button": "Let's go!",
			"old": rows, "new": rows, "animate": false, "intro": true}
	_reward = 0
	for r in rewards:
		_reward += r[1]
	GameData.add_bamboo(_reward)
	var santa := Accessories.try_grant_seasonal()      # Aralık: Noel Baba şapkası hediye
	Ads.level_won()
	Analytics.log_event("level_win", {
		"level": level,
		"duration_sec": _level_seconds(),
		"panda_hits": panda_hits,
		"drops": _drops,
		"swap_used": 1 if _swap_used else 0,
		"hard": 1 if Levels.is_peak(level) else 0,
		"reward": _reward,
		"win_streak": GameData.win_streak,
		"race_points": race.get("points", 0),
		"assist": _fail_streak,
	})
	_fail_streak = 0
	if first_clear and level in GOAL_LEVELS:
		Analytics.log_event("level_%d_complete" % level)
	beam_visual.modulate = Color.WHITE
	hud.show_win(level, rewards, _reward, panda_hits == 0 and _drops == 0, Accessories.next_goal(GameData.owned),
		GameData.bamboo, GameData.sunset_unlocked() and not had_sunset, Ads.rewarded_ready())
	_offer_logged = ""
	_log_offer("x2_bamboo")
	hud.set_win_streak(GameData.win_streak, true)
	hud.set_race_result(race, race_opened)
	if santa:
		hud.show_gift_line("Free Santa Hat!")
	if GameData.count_win() == GameData.PROMISE_WINS:   # günün 3. galibiyeti: yarın için somut sebep
		hud.set_next_teaser(GameData.promise_text())
	hud.set_next_teaser(_next_teaser())
	panda.celebrate()
	GameData.vibrate(60)
	if level >= REVIEW_MIN_LEVEL and panda_hits == 0:
		_ask_review_later()

# Kazanma kartından sonraki bildirim sorusu: cevap ne olursa olsun sonraki seviyeye geçilir.
func _on_reminder_answer(yes: bool) -> void:
	_reminders.answer(yes, "level_win")
	_on_next()

# Oyuncunun en mutlu anı: kazanma kartı açıldıktan biraz sonra (konfeti, "PERFECT").
# "Next"e erken basılıp reklam açıldıysa sorma (pencere reklamın üstüne çıkıp boşa giderdi);
# tersine, pencere hazırlanırken basılan "Next" reklamsız geçer (_on_next).
func _ask_review_later() -> void:
	var lv := level
	await get_tree().create_timer(1.2).timeout
	if phase == Phase.WON and level == lv and not Ads.busy():
		_review.maybe_ask("level_win")

# cause: analitik için kısa kod ("tilt" = devrildi, "panda" = pandaya 2. vuruş)
func _lose(reason: String, cause: String) -> void:
	phase = Phase.LOST
	_end_trick_hints()
	_lose_cause = cause
	# Continue'dan sonra tekrar kaybedince seri zaten geri yazılmıştı; yeniden sıfırlanır.
	_streak_lost = GameData.break_win_streak()
	if cause == "panda":
		# Kart açıkken ve reklam oynarken fizik sürer: eğik kiriş devrilmeye devam edip
		# Continue'dan dönünce anında "Out of balance!" oluyordu. Kaybedilen anı sakla;
		# Continue oraya döner (bekleyen yiyecek varsa o da geri gelir).
		var waiting: Food = current_food if current_food != null and current_food.freeze else null
		_take_snapshot(waiting)
	Analytics.log_event("level_fail", {
		"level": level,
		"cause": cause,
		"duration_sec": _level_seconds(),
		"placed": mini(_placed_count(), _target()),
		"target": _target(),
		"swap_used": 1 if _swap_used else 0,
		"win_streak": _streak_lost,
		"assist": _fail_streak,
	})
	if level == _fail_level:
		_fail_streak = mini(_fail_streak + 1, LOSS_ASSIST_MAX)
	if current_food and current_food.freeze:
		current_food.queue_free()
	current_food = null
	_set_guide(false)
	# Swap'ı varken kullanmadan kaybeden oyuncuya reklam değil ipucu: "Swap'ını kullan".
	var tip := ""
	if level >= SWAP_UNLOCK_LEVEL and GameData.swaps > 0 and not _swap_used:
		tip = "Tip: Swap a hard food!"
		_swap_hint = true
	hud.show_lose(reason, _lose_offer(), tip, _streak_lost, _pick_trick(cause))
	_offer_logged = ""
	_log_lose_offer()
	Sfx.play("lose")
	GameData.vibrate(80)

# Kiriş kritik açıya yaklaştıkça kızarır ve giderek hızlanarak yanıp söner —
# oyuncu devrilmeden önce "tehlike" hissini alsın.
func _update_tilt_warning(abs_deg: float) -> void:
	var k: float = clampf((abs_deg - TILT_WARN_DEG) / (TILT_LIMIT_DEG - TILT_WARN_DEG), 0.0, 1.0)
	if k <= 0.0:
		beam_visual.modulate = Color.WHITE
		return
	var pulse: float = 0.5 + 0.5 * sin(_t * lerpf(8.0, 20.0, k))
	var r: float = k * (0.55 + 0.45 * pulse)
	beam_visual.modulate = Color(1.0 + 0.3 * r, 1.0 - 0.7 * r, 1.0 - 0.7 * r)

# --- Swap yardımcısı ---

# Sıradaki (henüz bırakılmamış) zor yiyeceği sandviçe çevirir: seviye başına bir kez.
func _can_swap() -> bool:
	return level >= SWAP_UNLOCK_LEVEL and phase == Phase.PLAYING and not _swap_used and GameData.swaps > 0 \
		and current_food != null and current_food.freeze and not _dropping \
		and current_food.kind != Food.Kind.SANDWICH

func _try_swap() -> void:
	if not _can_swap():
		return
	var old := current_food
	var f := Food.new()
	f.setup(Food.Kind.SANDWICH)
	f.freeze = true
	f.collision_layer = 0
	f.collision_mask = 0
	f.position = old.position
	f.set_meta("seq", old.get_meta("seq", -1))
	f.golden = old.golden
	food_container.remove_child(old)
	old.queue_free()
	food_container.add_child(f)
	current_food = f
	_swap_used = true
	_swap_hint = false
	GameData.use_swap()
	if _swap_lesson:
		_end_swap_lesson(true)
	Analytics.log_event("swap_used", {"level": level, "food": old.kind, "swaps_left": GameData.swaps})
	# gövdeyi ölçeklemek fizikte sorun çıkarır; parlayarak belirsin
	f.modulate = Color(2.2, 2.2, 2.2)
	create_tween().tween_property(f, "modulate", Color.WHITE, 0.35)
	Sfx.play("swap")
	GameData.vibrate(30)

# Swap'ı bir kez ZORLA öğret (2026-11-16): oyuncunun önüne ikinci kez elma gelince oyun bekler,
# ekran kararır, yalnız Swap düğmesi parlak kalır, el ona basar; oyuncu Swap'a basınca elma
# sandviçe döner ve oyun sürer. Hakkı bitmişse ders için bir Swap hediye.
func _begin_swap_lesson() -> void:
	_swap_lesson = true
	if GameData.swaps <= 0:
		GameData.add_swaps(1)
	_holding = false
	_active_touch_index = -1
	_tutorial.stop()
	# ders boyunca fizik durur: kiriş ve yığın olduğu gibi kalır (oyuncu düğmeyi ararken devrilmesin,
	# "oyun beni haksız yere kaybettirdi" demesin); Swap'tan sonra kaldığı hızla sürer
	PhysicsServer2D.set_active(false)
	hud.set_swap_lesson(true)
	Analytics.log_event("swap_lesson_shown", {"level": level})

func _end_swap_lesson(done: bool) -> void:
	_swap_lesson = false
	PhysicsServer2D.set_active(true)
	_swap_hand.stop()
	hud.set_swap_lesson(false)
	if done:
		GameData.swap_taught = true
		GameData.save()
		Analytics.log_event("swap_lesson_done", {"level": level})

# Kazanma kartında sıradaki bölümün yeni yiyeceği ("Next level: new Toast!"): ilk bölümlerde
# oyuncuların bir kısmı bölümü kazanıp gidiyordu — devam etmek için bir merak yoktu.
func _next_teaser() -> String:
	var k := Levels.new_kind(level + 1)
	return "" if not FOOD_NAMES.has(k) else tr("Next level: new %s!") % tr(FOOD_NAMES[k])

func _level_seconds() -> int:
	return int(float(Time.get_ticks_msec() - _level_msec) / 1000.0)

# --- reklamlar (ads.gd) ---

# Kaybedince "reklam izle, +1 Swap ile tekrar dene".
func _on_ad_swap() -> void:
	if phase != Phase.LOST or Ads.busy():
		return
	Ads.show_rewarded(func(earned: bool):
		if earned and phase == Phase.LOST:
			GameData.add_swaps(1)
			Analytics.log_event("reward_ad_watched", {"placement": "swap", "level": level})
			_start_level(level, true))

# Kazanınca "reklam izle, bambuyu ikiye katla" (seviye başına bir kez).
func _on_ad_double() -> void:
	if _doubled or phase != Phase.WON or Ads.busy():
		return
	Ads.show_rewarded(func(earned: bool):
		if not earned or _doubled or phase != Phase.WON:
			return
		_doubled = true
		GameData.add_bamboo(_reward)
		Analytics.log_event("reward_ad_watched", {"placement": "x2_bamboo", "level": level})
		hud.set_win_total(_reward * 2, true, GameData.bamboo)
		Sfx.play("reward_big")
		hud.set_ad_visible(false))

# Sıralamada yükselince "Next" sonrası kart: kimi geçti, yeni sırası.
func _rank_up_pop(before: Array, after: Array, race: Dictionary) -> Dictionary:
	var you := 0
	for i in after.size():
		if after[i]["you"]:
			you = i
	var passed: int = race["old_rank"] - race["rank"]
	var msg := tr("You passed %s!") % after[you + 1]["name"] if passed == 1 else tr("You passed %d racers!") % passed
	msg += tr("\nNow %s place") % I18n.ordinal(race["rank"])
	return {"title": "Panda Race", "sub": tr("Ends in %s") % Race.format_left(Race.time_left()), "msg": msg,
		"button": "Continue", "old": before, "new": after, "animate": true}

# "Next": önce bekleyen yarış kartı (kartın "Continue"su buraya döner), sonra kurallar
# uygunsa (Ads.after_level) geçiş reklamı ve sonraki seviye.
func _on_next() -> void:
	if phase != Phase.WON or Ads.busy():
		return
	if not _race_pop.is_empty():
		var p := _race_pop
		_race_pop = {}
		if p.get("intro", false):
			GameData.race_seen = true   # menüdeki tek seferlik tanıtım artık gerekmez
			GameData.save()
		Analytics.log_event("race_card", {"kind": "intro" if p.get("intro", false) else "rank_up", "level": level})
		hud.show_race(p)
		return
	if level == REMIND_ASK_LEVEL and not _remind_asked and _reminders.should_ask():
		_remind_asked = true
		_reminders.prompt_shown("level_win")
		hud.show_reminder_ask()
		return
	var n := level + 1
	if _review.busy():         # değerlendirme penceresi hazırlanıyor/açık: bu sefer reklam yok
		_start_level(n)
		return
	Ads.after_level(level, func():
		if phase == Phase.WON and level == n - 1:
			_start_level(n))

# "+1 Swap" teklifi yalnız Swap'ı bitmiş oyuncuya: elinde Swap varken 4.'sü değersiz
# (seviye başına zaten 1 kullanılır) ve değersiz teklif reklam düğmesini ucuzlatır.
func _offer_swap_ad() -> bool:
	return level >= SWAP_UNLOCK_LEVEL and GameData.swaps == 0 and Ads.rewarded_ready()

# Kaybetme kartındaki tek teklif. Önce "Continue" (deneme başına bir kez): pandaya
# 2. vuruşta +1 can, devrilmede son yiyeceği geri al — ilk seviyelerde reklamsız ("_free"),
# sonra ödüllü reklamla. Ödüllü reklam yoksa (yüklenemedi / reklamlar kapalı) yine reklamsız:
# L9'da Continue birden kayboluyordu, ulaşanların yarısı orada kalıyordu. Continue yoksa
# Swap'ı bitmiş oyuncuya "+1 Swap".
func _lose_offer() -> String:
	_offer_free = false
	if not _continue_used and not _snap.is_empty() and _lose_cause in ["panda", "tilt"]:
		if level <= FREE_CONTINUE_MAX_LEVEL or not Ads.rewarded_ready():
			_offer_free = true
			return "continue_%s_free" % _lose_cause
		return "continue_" + _lose_cause
	return "swap" if _offer_swap_ad() else ""

func _on_continue() -> void:
	if phase != Phase.LOST or _continue_used or Ads.busy():
		return
	if _offer_free:
		_continue_level(true)
		return
	Ads.show_rewarded(func(earned: bool):
		if earned and phase == Phase.LOST and not _continue_used:
			_continue_level(false))

func _continue_level(free: bool) -> void:
	_continue_used = true
	if not free:
		Analytics.log_event("reward_ad_watched", {"placement": "continue_" + _lose_cause, "level": level})
	Analytics.log_event("level_continue", {"level": level, "cause": _lose_cause, "win_streak": _streak_lost,
		"free": 1 if free else 0})
	if _streak_lost > 0:
		GameData.restore_win_streak(_streak_lost)
		hud.set_win_streak(GameData.win_streak, false)
	hud.hide_banner()
	# devrilme: son yiyecek bırakılmadan önceki ana; panda: kaybedilen ana (bir can geri)
	_restore_snapshot()
	if _lose_cause == "panda":
		_set_panda_hits(MAX_PANDA_HITS - 1)
	phase = Phase.PLAYING
	beam_visual.modulate = Color.WHITE
	_holding = false
	_active_touch_index = -1
	_swap_pressing = false
	Sfx.play("reward")
	GameData.vibrate(40)

func _release_beam() -> void:
	if _beam_held:
		_beam_held = false
		beam.freeze = false

func _set_panda_hits(n: int) -> void:
	panda_hits = n
	panda.hits = n
	panda.mood = PandaArt.Mood.IDLE
	panda.queue_redraw()
	hud.set_lives(MAX_PANDA_HITS - n)

# Kirişin ve yerleşmiş yiyeceklerin durumu saklanır: oyuncu yiyeceği bıraktığında
# (devrilince Continue bu ana döner, bırakılan yiyecek yeniden elinde olur) ve
# pandaya 2. vuruşla kaybedildiğinde (Continue kaybedilen ana döner).
func _take_snapshot(f: Food) -> void:
	var rid := beam.get_rid()
	var foods := []
	for g in food_container.get_children():
		if g is Food and g != f and g.get_meta("landed", false) and not g.get_meta("gone", false) and not g.get_meta("lost", false):
			foods.append({"kind": g.kind, "xf": g.global_transform, "lv": g.linear_velocity,
				"av": g.angular_velocity, "seq": g.get_meta("seq", -1), "golden": g.golden})
	_snap = {
		"beam_xf": PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM),
		"beam_av": PhysicsServer2D.body_get_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY),
		"foods": foods,
		# f: oyuncunun elindeki (bırakılan ya da bekleyen) yiyecek; yoksa -1
		"kind": f.kind if f != null else -1, "seq": f.get_meta("seq", -1) if f != null else -1,
		"x": f.position.x if f != null else pivot.position.x,
		"panda_hits": panda_hits, "drops": _drops, "seq_index": _seq_index, "rng": _rng.state,
	}

# Bırakma anı bazen kiriş zaten hızla devrilirken yakalanır: o hâli aynen geri
# yüklemek reklam izleyen oyuncuyu iki karede tekrar kaybettirirdi. Bu yüzden hızlar
# sıfırlanır, eğim CONTINUE_MAX_DEG ile sınırlanır (yığın da kirişle birlikte döner)
# ve kiriş, oyuncunun koyduğu yiyecek bir yere değene kadar sabit tutulur.
func _restore_snapshot() -> void:
	for c in food_container.get_children():
		food_container.remove_child(c)
		c.queue_free()
	current_food = null
	_dropping = false
	var bxf: Transform2D = _snap["beam_xf"]
	var limit := deg_to_rad(CONTINUE_MAX_DEG)
	var turn := clampf(bxf.get_rotation(), -limit, limit) - bxf.get_rotation()
	var held := Transform2D(bxf.get_rotation() + turn, pivot.position)
	beam.freeze = true
	_beam_held = true
	beam.global_transform = held
	var rid := beam.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, held)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	for d in _snap["foods"]:
		var g := Food.new()
		g.setup(d["kind"])
		g.set_meta("landed", true)
		g.set_meta("seq", d["seq"])
		g.golden = d.get("golden", false)
		var fx: Transform2D = d["xf"]
		# FoodContainer dünya orijininde; yığın pivot etrafında kirişle aynı açıda döner
		g.transform = Transform2D(fx.get_rotation() + turn, pivot.position + (fx.origin - pivot.position).rotated(turn))
		food_container.add_child(g)
	_set_panda_hits(_snap["panda_hits"])
	_drops = _snap["drops"]
	_seq_index = _snap["seq_index"]
	_rng.state = _snap["rng"]
	# elindeki yiyecek bıraktığı yerde yeniden bekler; yoksa sıradaki gelir
	if _snap["kind"] < 0:
		_spawn_wait = SPAWN_DELAY
		return
	var f := Food.new()
	f.setup(_snap["kind"])
	f.set_meta("seq", _snap["seq"])
	f.golden = _golden.has(_snap["seq"])
	f.freeze = true
	f.collision_layer = 0
	f.collision_mask = 0
	f.position = Vector2(_snap["x"], HOVER_Y)
	food_container.add_child(f)
	current_food = f
	f.modulate = Color(2.2, 2.2, 2.2)
	create_tween().tween_property(f, "modulate", Color.WHITE, 0.35)

# Ödüllü reklam sonradan yüklendiyse kartta teklif belirsin (ya da kullanıldıysa gizlensin).
func _refresh_ad_offer() -> void:
	if phase == Phase.WON:
		hud.set_ad_visible(not _doubled and Ads.rewarded_ready())
		if not _doubled:
			_log_offer("x2_bamboo")
	elif phase == Phase.LOST:
		hud.set_lose_offer(_lose_offer())
		_log_lose_offer()

# Analitik: kartta gösterilen teklif, kart başına bir kez (ad_offer_shown ÷ reward_ad_watched =
# izlenme oranı). ad_ready=0: teklif yeri vardı ama ödüllü reklam hazır değildi (düğme yok ya da
# Continue reklamsız verildi) — reklam gelmeyen anlar. Reklam sonradan yüklenirse ad_ready=1 ile
# bir kez daha loglanır; hazırken kaybolursa yeniden loglanmaz.
func _log_offer(placement: String) -> void:
	if placement == "" or _offer_logged == placement:
		return
	var ready := Ads.rewarded_ready()
	if not ready and _offer_logged == placement + ":0":
		return
	_offer_logged = placement if ready else placement + ":0"
	Analytics.log_event("ad_offer_shown", {"placement": placement, "level": level, "ad_ready": 1 if ready else 0})

# Kaybetme kartı: _lose_offer()'ın seçtiği teklif. Teklif yoksa ama Swap'ı bitmiş oyuncuya
# reklam hazır olmadığı için "+1 Swap" gösterilemediyse "swap" ad_ready=0 olarak sayılır.
func _log_lose_offer() -> void:
	var offer := _lose_offer()
	if offer == "" and level >= SWAP_UNLOCK_LEVEL and GameData.swaps == 0 and not Ads.rewarded_ready():
		offer = "swap"
	_log_offer(offer)

# Swap düğmesi. (Kart ve menü düğmeleri dokunuşu kendileri yakalar — UiKit.Btn.) true = dokunuş arayüze gitti,
# oyun (yiyecek tutma/bırakma, tekrar dene) görmesin.
func _tap_ui(pos: Vector2) -> bool:
	if (phase == Phase.PLAYING or phase == Phase.HOLDING) and hud.swap_rect().grow(12).has_point(pos):
		# Swap bırakınca (dokunup kaldırınca) çalışır: yiyeceği sağa sürmek için alt köşeye
		# basan oyuncu yiyeceğin gelmediğini görüp parmağını kaydırır, hak boşa gitmez.
		_swap_pressing = true
		return true
	return false

# --- yiyecek hareketi ---

# Bekleyen yiyecek parmağı izler (kare hızında, akıcı olsun diye _process'te).
func _update_food(delta: float) -> void:
	var f := current_food
	if f == null or not f.freeze or not HOVER_DROP or _dropping:
		_set_guide(false)
		return
	if _holding:
		f.position.x = _lane_x(_touch_x)
	_update_guide(f)
	_update_drop_target(f, delta)

# 1. seviye hiç kazanılmadıysa koçluk açık: her yiyecekte hedef halkası, beklerken el.
# İlk ölçümde oyuncuların ~%44'ü 1. seviyeyi geçemedi; el yalnız ilk yiyecekte çıkıyordu,
# ikincisini çoğu aynı tarafa bırakıp kirişi deviriyordu.
func _coaching() -> bool:
	return level == 1 and GameData.best_level <= 1

# Kirişi dengeleyen bırakma yeri (dünya x). Yük pivotun üstünde: kiriş ters sarkaç gibi,
# torku eşitlemek yetmez, yatıklık kendiliğinden düzelmez. Bu yüzden torkun tersine ek
# olarak eğime ve dönme hızına karşı da düzeltir (sağa yatıksa biraz daha sola).
# Pandanın üstüne düşmesin diye ondan uzak tutulur; boş kirişte pandanın solu.
func _balance_x(f: Food) -> float:
	var x := _balance_rel(f)
	if absf(x) < COACH_BALANCED:
		x = -TUTORIAL_OFFSET
	var min_off := maxf(COACH_PANDA_CLEAR, PANDA_HIT_HALF_WIDTH + f.half_w * 0.5 + 10.0)
	if absf(x) < min_off:
		x = min_off * signf(x)
	return pivot.position.x + clampf(x, -COACH_MAX_OFFSET, COACH_MAX_OFFSET)

# Pivota göre dengeleyen yer (ham; pandadan uzak tutma ve sınırlar uygulanmamış)
func _balance_rel(f: Food) -> float:
	var sum := 0.0
	for c in food_container.get_children():
		if c is Food and c != f and c.get_meta("landed", false) \
				and not c.get_meta("gone", false) and not c.get_meta("lost", false):
			sum += c.mass * beam.to_local(c.global_position).x
	return -sum / f.mass - rad_to_deg(_beam_angle()) * COACH_TILT_GAIN - beam.angular_velocity * COACH_SPIN_GAIN

func _update_drop_target(f: Food, delta: float) -> void:
	var mode := "coach" if _coaching() else (_ring_kind if f.get_instance_id() == _ring_food_id else "")
	if mode == "" or phase != Phase.PLAYING:
		_hide_drop_target()
		return
	# halka kirişle birlikte yumuşakça kayar (dönme hızı terimi titretmesin); yeni yiyecekte atlar
	var want := _balance_x(f)
	if mode == "heavy":
		want = _heavy_x(f)
	elif mode == "apple":
		want = _apple_x(f, want, delta)
	_coach_x = want if f.get_instance_id() != _coach_food_id else lerpf(_coach_x, want, 1.0 - exp(-COACH_SMOOTH * delta))
	_coach_food_id = f.get_instance_id()
	var xf := f.global_transform
	xf.origin.x = _coach_x
	var motion := Vector2(0, 1400)
	var res := get_world_2d().direct_space_state.cast_motion(_shape_query(f, xf, motion))
	var safe: float = res[0] if res.size() > 0 else 1.0
	_drop_target.active = true
	_drop_target.at = xf.translated(motion * safe).origin + Vector2(0, f.half_h)
	_drop_target.good = absf(f.global_position.x - xf.origin.x) < COACH_TOLERANCE

func _hide_drop_target() -> void:
	if _drop_target.active:
		_drop_target.active = false
		_drop_target.queue_redraw()

# 1. seviyede (koçluk açıkken) bekleyen yiyecek dururken el sürükle-bırakı gösterir:
# kirişi dengeleyecek tarafa (hedef halkasına). Dokununca kaybolur.
func _update_tutorial(delta: float) -> void:
	var f := current_food
	var show := _coaching() and phase == Phase.PLAYING \
		and f != null and f.freeze and not _dropping and not _holding
	# giriş kartı silinsin; oyuncu kendisi denemek isterse önce o dokunsun
	_tutorial_idle = _tutorial_idle + delta if show else 0.0
	if _tutorial_idle < TUTORIAL_DELAY:
		_tutorial.stop()
		return
	var to := Vector2(_coach_x, f.global_position.y)
	var xf := get_canvas_transform()
	_tutorial.play(xf * f.global_position, xf * to, f.kind, xf.get_scale().x)
	if not _tutorial_logged:
		_tutorial_logged = true
		Analytics.log_event("tutorial_begin")

# 2. seviyede (oyuncu kuralı henüz öğrenmediyse) bekleyen yiyecek pandaya düşecek
# yerdeyse: kılavuz çizgi nabız gibi atar, pandanın yanında uyarı çıkar, panda endişelenir.
# Seviye kazanılınca ya da pandaya bir kez vurulunca kalıcı olarak kapanır.
func _update_panda_tip() -> void:
	var f := current_food
	var on := not GameData.panda_tip_done and level == PANDA_TIP_LEVEL and phase == Phase.PLAYING \
		and f != null and f.freeze and not _dropping and _guide.active and _guide.danger
	_guide.emphasis = on
	var teach := on                                  # 2. seviyenin bırakmadan önceki uyarısı
	on = on or (_soft_tip_t > 0.0 and (phase == Phase.PLAYING or phase == Phase.HOLDING))
	_panda_tip_on = on
	if not on:
		_panda_tip.hide_tip()
		return
	_panda_tip.show_at(panda.get_global_transform_with_canvas() * Vector2(0, -68))
	# analitik yalnız 2. seviye uyarısını sayar (1. seviyenin vuruş sonrası uyarısı: panda_soft_hit)
	if teach and not _panda_tip_logged:
		_panda_tip_logged = true
		Analytics.log_event("panda_tip_shown")

# 1. seviyede (koçluk açıkken) kiriş eğikken ve sıradaki yiyecek beklerken panda
# "Balance it!" der; kiriş düzelince susar (titremesin diye iki eşikli).
func _update_balance_tip() -> void:
	var f := current_food
	var deg := absf(rad_to_deg(_beam_angle()))
	var waiting := _coaching() and phase == Phase.PLAYING and f != null and f.freeze and not _dropping
	_balance_tip_on = waiting and deg >= (COACH_TIP_OFF_DEG if _balance_tip_on else COACH_TIP_DEG)
	if not _balance_tip_on:
		_balance_tip.hide_tip()
		return
	_balance_tip.flip = _coach_x > pivot.position.x   # baloncuk hedefin karşı tarafında
	_balance_tip.show_at(panda.get_global_transform_with_canvas() * Vector2(0, -68))

# Düşüş fizik adımlarında: kiriş ve düşen yiyecek aynı adımlarla ilerlesin.
# _process'teyken yavaş karelerde (takılma, zayıf telefon) bir karede birkaç
# fizik adımı geçip kiriş duran yiyeceğin içine dönüyordu; tarama da başlangıçta
# iç içe olduğu cismi yok saydığı için yiyecek kirişin içinden geçiyordu.
func _physics_process(delta: float) -> void:
	if phase == Phase.WON or phase == Phase.LOST:
		return
	_assist_beam()
	var f := current_food
	if f == null or not f.freeze:
		return
	if HOVER_DROP:
		if not _dropping:
			return
		_drop_speed = minf(_drop_speed + DROP_ACCEL * delta, DROP_MAX_SPEED)
		if _sweep(f, Vector2(0, _drop_speed * delta)):
			_on_touchdown(f)
	else:
		_steer(delta)
		if _sweep(f, Vector2(0, FALL_SPEED * delta)):
			_on_touchdown(f)

func _assist_beam() -> void:
	var k: float = BEAM_ASSIST_BY_LEVEL[level - 1] if level <= BEAM_ASSIST_BY_LEVEL.size() else 0.0
	k += LOSS_ASSIST_STEP * _fail_streak
	if k <= 0.0 or beam.freeze or (phase != Phase.PLAYING and phase != Phase.HOLDING):
		return
	var cap := deg_to_rad(BEAM_ASSIST_MAX_DEG)
	beam.apply_torque(-clampf(_beam_angle(), -cap, cap) * BEAM_ASSIST * k)

func _lane_x(screen_x: float) -> float:
	return clampf(screen_x, pivot.position.x - MAX_LANE_OFFSET, pivot.position.x + MAX_LANE_OFFSET)

func _set_guide(on: bool) -> void:
	if _guide.active != on:
		_guide.active = on
		_guide.queue_redraw()
	if not on:
		_hide_drop_target()
		_balance_tip_on = false
		_balance_tip.hide_tip()

func _update_guide(f: Food) -> void:
	var space := get_world_2d().direct_space_state
	var motion := Vector2(0, 1400)
	var res := space.cast_motion(_shape_query(f, f.global_transform, motion))
	var safe: float = res[0] if res.size() > 0 else 1.0
	var land := f.global_transform.translated(motion * safe)
	_guide.active = true
	_guide.from = f.global_position + Vector2(0, f.half_h + 6)
	_guide.to = land.origin + Vector2(0, f.half_h)
	# cast_motion'ın "güvenli" noktası bu uzunlukta ~5 px hassas: yiyecek kirişin 5 px
	# üstünde kalabiliyor ve _lands_on_panda'nın 3 px'lik yoklaması kirişe yetişemiyordu
	# (panda üstündeyken çizgi bazen kırmızı olmuyordu). Temas noktasıyla (unsafe) bak.
	var unsafe: float = res[1] if res.size() > 1 else 1.0
	_guide.danger = safe < 1.0 and _lands_on_panda(f, f.global_transform.translated(motion * unsafe))
	_guide.queue_redraw()

func _steer(delta: float) -> void:
	# Eski mod: parmak basılı kaldıkça yiyecek dokunulan tarafa sabit hızla kayar
	# ve kirişin ucuna (MAX_LANE_OFFSET) kadar gidebilir; parmak kalkınca durur.
	if not _holding or not _is_steerable(current_food):
		return
	var dir: float = sign(_touch_x - pivot.position.x)
	var target_x: float = pivot.position.x + dir * MAX_LANE_OFFSET
	var dx: float = move_toward(current_food.position.x, target_x, STEER_SPEED * delta) - current_food.position.x
	if dx != 0.0:
		_sweep(current_food, Vector2(dx, 0))   # yandaki bir yığının içine kaymasın

func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.MENU:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_N: _start_level(level + 1)
			KEY_B: _start_level(level - 1)
			KEY_R: _start_level(level, true)
		return
	if OS.is_debug_build() and _dev_shortcut(event):
		return
	var ui_press: bool = (event is InputEventScreenTouch and event.pressed and _active_touch_index == -1) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if ui_press and _tap_ui(event.position):
		return
	if _swap_pressing and ((event is InputEventScreenTouch and not event.pressed) \
			or (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT)):
		_swap_pressing = false
		if hud.swap_rect().grow(12).has_point(event.position):
			_try_swap()
		return
	if _swap_lesson:
		return                           # derste yiyecek tutulamaz/bırakılamaz: yalnız Swap
	if event is InputEventScreenTouch:
		if event.pressed:
			# Zaten aktif bir parmak varsa, yeni parmağı tamamen yok say
			if _active_touch_index != -1:
				return
			_active_touch_index = event.index
			_press(event.position.x)
		elif event.index == _active_touch_index:
			_active_touch_index = -1
			_release()
	elif event is InputEventScreenDrag:
		if event.index == _active_touch_index:
			_touch_x = _world_x(event.position.x)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position.x)
		else:
			_release()
	elif event is InputEventMouseMotion and _holding:
		_touch_x = _world_x(event.position.x)

# Yalnız test (debug) sürümünde: seviye başlığına dokun = sonraki seviye,
# uzun bas = önceki seviye, oyun sırasında ikinci parmak = seviyeyi yeniden başlat.
# Release sürümde hiç çağrılmaz. true = olay kısayola gitti, oyun görmesin.
func _dev_shortcut(event: InputEvent) -> bool:
	if not event is InputEventScreenTouch:
		return false
	if event.pressed:
		if _active_touch_index != -1 and event.index != _active_touch_index:
			_holding = false
			_active_touch_index = -1
			_start_level(level, true)
			return true
		if event.position.y < 150.0 and _active_touch_index == -1:
			_dev_touch_index = event.index
			_dev_press_msec = Time.get_ticks_msec()
			return true
	elif event.index == _dev_touch_index:
		_dev_touch_index = -1
		if Time.get_ticks_msec() - _dev_press_msec >= DEV_LONG_PRESS_MS:
			_start_level(level - 1)
		else:
			_start_level(level + 1)
		return true
	return false

func _press(x: float) -> void:
	if phase == Phase.WON or phase == Phase.LOST:
		return   # kartın düğmeleri karar verir (Next / Try again / Home)
	_holding = true
	_touch_x = _world_x(x)

# Ekrandaki dokunuş x'i -> dünya x'i (oyun kamerası yakınlaşmış olabilir).
func _world_x(screen_x: float) -> float:
	return (get_canvas_transform().affine_inverse() * Vector2(screen_x, 0.0)).x

func _release() -> void:
	if not _holding:
		return   # bu dokunuş seviyeyi başlatmak için kullanıldı
	_holding = false
	if HOVER_DROP and current_food and current_food.freeze and not _dropping:
		# anlık dokunuşta da parmağın olduğu yere düşsün
		current_food.position.x = _lane_x(_touch_x)
		_take_snapshot(current_food)
		_dropping = true
		_drop_speed = DROP_START_SPEED

func _spawn_food() -> void:
	var f := Food.new()
	var seq_before := _seq_index
	f.setup(_next_kind())
	# seviye listesindeki sırası (ilerleme şeridindeki simgesi); havuzdan geldiyse -1
	f.set_meta("seq", seq_before if _seq_index > seq_before else -1)
	f.golden = _golden.has(f.get_meta("seq"))
	f.freeze = true
	f.gravity_scale = 1.0
	# Donmuşken (düz iniş sırasında) çarpışma tamamen kapalı — donmuş cisim
	# itilemediği için ona değen her şeyin tepki kuvveti tamamen kirişe
	# gidip sert bir sarsıntı yaratıyordu. İnişi kendi şekil taramamız (_sweep) yönetiyor.
	f.collision_layer = 0
	f.collision_mask = 0
	var x := pivot.position.x
	if HOVER_DROP and _holding:
		x = _lane_x(_touch_x)
	f.position = Vector2(x, HOVER_Y if HOVER_DROP else 140.0)
	food_container.add_child(f)
	current_food = f
	_dropping = false
	_spawn_wait = SPAWN_DELAY
	if f.kind == Food.Kind.APPLE:
		GameData.apples_seen += 1
		GameData.save()
		if GameData.apples_seen >= 2 and not GameData.swap_taught and level >= SWAP_UNLOCK_LEVEL and not _swap_used:
			_begin_swap_lesson()
	_ring_kind = _ring_for(f)
	_ring_food_id = f.get_instance_id()
	_apple_spot = {}
	_apple_scan_t = 0.0
	if _ring_kind != "":
		Analytics.log_event("trick_ring_shown", {"trick": _ring_kind, "level": level})
	Sfx.play("pop", -9.0, 1.0, 0.06)
	# "pop" diye büyüyerek belirir + kısa ışık halkası (yiyecekle birlikte kayar)
	f.vis = Vector2(0.45, 0.45)
	create_tween().tween_property(f, "vis", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.ring(f, Vector2.ZERO)

# Üst şeritteki kuyruk: havada bekleyenden SONRA gelecek en çok 3 yiyecek [tür, altın mı].
# Liste bitince kısalır; havuzdan gelecek yedekler önceden bilinmez, gösterilmez.
func _queue_preview() -> Array:
	var foods: Array = _level_data["foods"]
	var q := []
	for i in range(_seq_index, mini(_seq_index + 3, foods.size())):
		q.append([foods[i], _golden.has(i)])
	return q

# Seviyenin sıradaki yiyeceği; liste bittiyse (bir yiyecek düştüğü ya da
# pandaya çarptığı için ek parça gerekiyorsa) seviyenin havuzundan.
func _next_kind() -> int:
	var foods: Array = _level_data["foods"]
	if _seq_index < foods.size():
		_seq_index += 1
		return foods[_seq_index - 1]
	var pool: Array = _level_data["pool"]
	return pool[_rng.randi() % pool.size()]

# --- çarpışma sorguları ---

func _shape_query(food: Food, xform: Transform2D, motion: Vector2) -> PhysicsShapeQueryParameters2D:
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = food.shape
	q.transform = xform
	q.motion = motion
	q.exclude = [food.get_rid()]
	q.collision_mask = 1
	return q

# Yiyeceği gerçek şekliyle `motion` kadar kaydırır; yolda bir şeye (kiriş ya da
# yerleşmiş yiyecek) değecekse tam değmeden önceki noktada durur -> iç içe geçme
# olmaz. Tek bir orta ışını geniş şekillerin kenarını kaçırıyordu. true = temas.
func _sweep(food: Food, motion: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	# cast_motion başlangıçta iç içe olduğu cismi yok sayar: kiriş yiyeceğe
	# değmiş/girmişse taramaya hiç başlama, temas say (hemen yerleşir).
	if not space.intersect_shape(_shape_query(food, food.global_transform, Vector2.ZERO), 1).is_empty():
		return true
	var res := space.cast_motion(_shape_query(food, food.global_transform, motion))
	var safe: float = res[0] if res.size() > 0 else 1.0
	food.global_position += motion * safe
	return safe < 1.0

func _is_steerable(food: Food) -> bool:
	# Altında (kirişe ya da bir yığına) STEER_LOCK_DISTANCE'tan yakın bir şey
	# varsa artık yön değiştirtme — geç yönlendirme yiyeceği yığının içine
	# sokup fizik açılınca sert bir itmeye yol açıyordu.
	var space := get_world_2d().direct_space_state
	var res := space.cast_motion(_shape_query(food, food.global_transform, Vector2(0, STEER_LOCK_DISTANCE)))
	return res.size() == 0 or res[0] >= 1.0

# `xform` konumunda duran yiyecek doğrudan kirişe, pandanın olduğu yere mi
# değiyor? (yığının üstüne inmek sayılmaz) Şekli birkaç piksel aşağıda sorgular.
func _lands_on_panda(food: Food, xform: Transform2D) -> bool:
	var space := get_world_2d().direct_space_state
	var probe := _shape_query(food, xform.translated(Vector2(0, 3)), Vector2.ZERO)
	for hit in space.intersect_shape(probe, 8):
		if hit["collider"] == beam:
			var lx: float = absf(beam.to_local(xform.origin).x)
			return lx <= PANDA_HIT_HALF_WIDTH + food.half_w * 0.5
	return false

func _on_touchdown(food: Food) -> void:
	_dropping = false
	_release_beam()
	if _lands_on_panda(food, food.global_transform):
		_panda_hit(food)
	else:
		_land_food(food)

func _panda_hit(food: Food) -> void:
	# Pandanın kafasına düşen/kayan yiyecek sayılmaz, kaybolur.
	food.set_meta("gone", true)
	food.collision_layer = 0
	food.collision_mask = 0
	if food == current_food:
		current_food = null
		_spawn_wait = SPAWN_DELAY
	Fx.puff(self, food.global_position)              # "puf" bulutu + yıldızlar, yiyecek hızla söner
	var fade := create_tween()
	fade.tween_property(food, "modulate:a", 0.0, 0.14)
	fade.tween_callback(food.queue_free)

	if level == SOFT_PANDA_LEVEL:                    # can gitmez: kural öğretilir
		Sfx.play("bonk")
		GameData.vibrate(50)
		panda.set_hits(1)                            # irkilme ve "ah" yüzü…
		panda.hits = 0                               # …ama yara bandı yok
		panda.queue_redraw()
		_soft_tip_t = SOFT_TIP_SECONDS
		Analytics.log_event("panda_soft_hit", {"level": level})
		return
	panda_hits += 1
	if level == PANDA_TIP_LEVEL:
		GameData.complete_panda_tip()
	Sfx.play("bonk")
	GameData.vibrate(50)
	panda.set_hits(panda_hits)
	hud.lose_life(MAX_PANDA_HITS - panda_hits, panda.get_global_transform_with_canvas() * Vector2(0, -68))
	if panda_hits >= MAX_PANDA_HITS:
		_lose("Ouch! Poor panda!", "panda")

func _land_food(body: Food) -> void:
	if body.get_meta("landed", false):
		return
	body.set_meta("landed", true)
	body.freeze = false
	body.collision_layer = 1
	body.collision_mask = 1
	body.linear_velocity = Vector2.ZERO
	body.angular_velocity = 0.0
	# dönme serbest: düz yiyecekler kendiliğinden devrilmez, yuvarlaklar gerçekten yuvarlanır

	# konma sesi yiyeceğin ağırlığına göre: karpuz tok ve derin, elma hafif
	var snd := "land_heavy" if body.mass >= 1.5 else ("land_mid" if body.mass >= 0.75 else "land_light")
	Sfx.play(snd, -2.0, 1.0, 0.06)
	# konunca ezilip toparlanır (ağır olan daha çok) + kendi renginde kırıntılar (ağırda darbe çizgileri)
	var sq := clampf(0.14 + 0.08 * body.mass, 0.16, 0.28)
	var t := create_tween()
	t.tween_property(body, "vis", Vector2(1.0 + sq * 0.8, 1.0 - sq), 0.06).set_ease(Tween.EASE_OUT)
	t.tween_property(body, "vis", Vector2(1.0 - sq * 0.25, 1.0 + sq * 0.3), 0.09).set_trans(Tween.TRANS_SINE)
	t.tween_property(body, "vis", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)
	Fx.land(self, body.global_position + Vector2(0.0, body.half_h).rotated(body.rotation), body)

	if not GameData.tutorial_done:
		GameData.complete_tutorial()
		Analytics.log_event("tutorial_complete", {"duration_sec": _level_seconds()})
	if _ring_kind != "" and body.get_instance_id() == _ring_food_id:
		_ring_landed(body)
	if body == current_food:
		current_food = null
		_spawn_wait = SPAWN_DELAY

# --- numaralar: halka, baloncuk, kayıp ipucu (2026-12-12) ---

# Seviye bitince (kazanma/kaybetme) halka ve baloncuk kartın üstünde kalmasın.
func _end_trick_hints() -> void:
	_ring_kind = ""
	_trick_tip_t = 0.0
	_trick_tip.hide_tip()
	if not _coaching():
		_hide_drop_target()

# Bu yiyecekte numara halkası gösterilsin mi? İlk karpuzlarda "pandaya yakın", ilk elmalarda
# "iki yiyeceğin arasına". 1. seviye koçu ve Swap dersi varken gösterilmez.
func _ring_for(f: Food) -> String:
	if _coaching() or _swap_lesson:
		return ""
	if f.kind == Food.Kind.WATERMELON and GameData.ring_heavy < TRICK_RINGS:
		return "heavy"
	if f.kind == Food.Kind.APPLE and GameData.ring_apple < TRICK_RINGS:
		return "apple"
	return ""

# Ağır yiyecek: dengeleyen tarafta ama pandanın hemen yanında (uzakta tork büyür).
func _heavy_x(f: Food) -> float:
	var rel := _balance_rel(f)
	var side := signf(rel) if absf(rel) > COACH_BALANCED else -1.0
	var min_off := maxf(COACH_PANDA_CLEAR, PANDA_HIT_HALF_WIDTH + f.half_w * 0.5 + 10.0)
	return pivot.position.x + side * clampf(absf(rel), min_off, maxf(min_off, HEAVY_RING_MAX))

func _apple_x(f: Food, balance: float, delta: float) -> float:
	_apple_scan_t -= delta
	if _apple_scan_t <= 0.0 or _apple_spot.is_empty():
		_apple_scan_t = APPLE_SCAN_EVERY
		_apple_spot = _find_apple_spot(f, balance)
	return _apple_spot["x"]

# Elmanın yuvarlanmayacağı yer: kiriş boyunca bırakma yerlerini dener, elmanın ineceği
# noktada iki yanında da bir şey varsa (iki yiyecek arası çukur / boşluk) en iyisi; yoksa
# bir yiyeceğin yanı (kiriş eğikse alçak taraftaki yanı). Hiçbiri yoksa dengeleyen yer.
# Eşitlikte dengeleyen yere en yakın olan seçilir. Pandanın üstü ve yakını hiç denenmez.
func _find_apple_spot(f: Food, balance: float) -> Dictionary:
	var space := get_world_2d().direct_space_state
	var best := {"x": balance, "score": 0}
	var best_d := INF
	var min_off := maxf(COACH_PANDA_CLEAR, PANDA_HIT_HALF_WIDTH + f.half_w * 0.5 + 10.0)
	var tilt := rad_to_deg(_beam_angle())
	var downhill := 0 if absf(tilt) < 3.0 else (1 if tilt > 0.0 else -1)   # +: sağ alçakta
	var motion := Vector2(0, 1400)
	var rel := -APPLE_SCAN_RANGE
	while rel <= APPLE_SCAN_RANGE:
		if absf(rel) >= min_off:
			var xf := Transform2D(0.0, Vector2(pivot.position.x + rel, f.global_position.y))
			var res := space.cast_motion(_shape_query(f, xf, motion))
			if res.size() > 1 and res[0] < 1.0:
				var land := xf.translated(motion * res[0])
				if not _lands_on_panda(f, xf.translated(motion * res[1])):
					var score := _apple_walls(f, land, downhill)
					var d := absf(land.origin.x - balance)
					if score > best["score"] or (score == best["score"] and score > 0 and d < best_d):
						best = {"x": land.origin.x, "score": score}
						best_d = d
		rel += APPLE_SCAN_STEP
	return best

func _apple_walls(f: Food, land: Transform2D, downhill: int) -> int:
	var space := get_world_2d().direct_space_state
	var left := not space.intersect_shape(_shape_query(f, land.translated(Vector2(-APPLE_WALL_PROBE, -4.0)), Vector2.ZERO), 1).is_empty()
	var right := not space.intersect_shape(_shape_query(f, land.translated(Vector2(APPLE_WALL_PROBE, -4.0)), Vector2.ZERO), 1).is_empty()
	if left and right:
		return 2
	if (left and downhill <= 0) or (right and downhill >= 0):
		return 1
	return 0

func _ring_landed(body: Food) -> void:
	var hit := absf(body.global_position.x - _coach_x) < COACH_TOLERANCE * 1.5
	if _ring_kind == "heavy":
		GameData.ring_heavy += 1
	else:
		GameData.ring_apple += 1
	GameData.save()
	Analytics.log_event("trick_ring_used", {"trick": _ring_kind, "level": level, "hit": 1 if hit else 0})
	_ring_kind = ""
	_hide_drop_target()

func _ring_text() -> String:
	if _ring_kind == "heavy":
		return "Close to the panda!"
	match int(_apple_spot.get("score", 0)):
		2: return "In the gap — no rolling!"
		1: return "Next to a snack!"
	return "Apples roll away!"

func _on_apple_lost() -> void:
	if phase != Phase.PLAYING or GameData.trick_count("apple_bubble") >= APPLE_BUBBLE_MAX:
		return
	_trick_tip_text = "Try a gap between snacks!"
	_trick_tip_t = 2.8
	if not _apple_bubble_logged:
		_apple_bubble_logged = true
		GameData.add_trick("apple_bubble")
		Analytics.log_event("trick_tip_shown", {"trick": "apple", "level": level, "where": "bubble"})

# Pandanın yeşil baloncuğu: halka varken numarayı söyler; elma düşünce kısa bir öneri.
func _update_trick_tip(delta: float) -> void:
	_trick_tip_t = maxf(0.0, _trick_tip_t - delta)
	var f := current_food
	var ring_on := _drop_target.active and _ring_kind != "" and f != null \
		and f.get_instance_id() == _ring_food_id and phase == Phase.PLAYING
	var text := ""
	if ring_on:
		text = _ring_text()
	elif _trick_tip_t > 0.0 and (phase == Phase.PLAYING or phase == Phase.HOLDING):
		text = _trick_tip_text
	if text == "" or _panda_tip_on or _balance_tip_on:
		_trick_tip.hide_tip()
		return
	if text != _trick_tip.text:
		_trick_tip.text = text
		_trick_tip.hide_tip()          # yeni metin yeniden "pop" yapsın
	_trick_tip.flip = ring_on and _coach_x > pivot.position.x   # baloncuk halkayı kapatmasın
	_trick_tip.show_at(panda.get_global_transform_with_canvas() * Vector2(0, -68))

# Kayıp kartının ipucu: kaybın nedenine uyan, henüz TRICK_TIP_MAX kez gösterilmemiş ilk numara.
func _pick_trick(cause: String) -> String:
	var ids: Array[String] = []
	if cause == "panda":
		ids = ["aim"]
	elif cause == "tilt":
		if _heavy_far():
			ids.append("heavy")
		if _apples_lost > 0:
			ids.append("apple")
		if _one_sided():
			ids.append("sides")
	for id in ids:
		if GameData.trick_count(id) < TRICK_TIP_MAX:
			GameData.add_trick(id)
			Analytics.log_event("trick_tip_shown", {"trick": id, "level": level, "where": "lose"})
			return TRICK_TIPS[id]
	return ""

func _settled_foods() -> Array:
	var out := []
	for c in food_container.get_children():
		if c is Food and c.get_meta("landed", false) and not c.get_meta("gone", false) and not c.get_meta("lost", false):
			out.append(c)
	return out

# Devrilen tarafta pandadan uzak duran ağır bir yiyecek var mı?
func _heavy_far() -> bool:
	var side := signf(_beam_angle())
	for c in _settled_foods():
		var lx := beam.to_local(c.global_position).x
		if c.mass >= HEAVY_MASS and signf(lx) == side and absf(lx) > HEAVY_NEAR:
			return true
	return false

# Yük tek tarafa mı yığılmış? (devrilen tarafın ağırlığı diğerinin en az iki katı)
func _one_sided() -> bool:
	var side := signf(_beam_angle())
	var m_tip := 0.0
	var m_other := 0.0
	var n_tip := 0
	for c in _settled_foods():
		var lx := beam.to_local(c.global_position).x
		if signf(lx) == side:
			m_tip += c.mass
			n_tip += 1
		else:
			m_other += c.mass
	return n_tip >= 2 and m_tip >= 2.0 * m_other
