extends CanvasLayer
## Live camera feed drawn behind the 3D scene (AR-style background).
## Works with Godot 4.4+ CameraServer (Android back camera, desktop webcams).
## If the feed can't start, `failed` is emitted and the match falls back to the virtual arena.

signal failed(reason: String)
signal started

const SHADER := """
shader_type canvas_item;
uniform sampler2D tex_a : filter_linear;
uniform sampler2D tex_b : filter_linear;
uniform int mode = 0;      // 0 = RGB, 1 = YCbCr single image, 2 = YCbCr separate planes
uniform int rot = 0;       // 0,1,2,3 -> 0/90/180/270 degrees
uniform bool flip_x = false;
uniform vec2 uv_scale = vec2(1.0, 1.0);

void fragment() {
	vec2 uv = (UV - 0.5) * uv_scale + 0.5;
	if (rot == 1) uv = vec2(uv.y, 1.0 - uv.x);
	else if (rot == 2) uv = vec2(1.0 - uv.x, 1.0 - uv.y);
	else if (rot == 3) uv = vec2(1.0 - uv.y, uv.x);
	if (flip_x) uv.x = 1.0 - uv.x;
	vec3 c;
	if (mode == 0) {
		c = texture(tex_a, uv).rgb;
	} else {
		vec3 ycc;
		if (mode == 1) {
			ycc = texture(tex_a, uv).rgb;
			ycc.gb -= vec2(0.5);
		} else {
			ycc.r = texture(tex_a, uv).r;
			ycc.gb = texture(tex_b, uv).rg - vec2(0.5);
		}
		c = mat3(vec3(1.0, 1.0, 1.0), vec3(0.0, -0.344, 1.772), vec3(1.402, -0.714, 0.0)) * ycc;
	}
	COLOR = vec4(c, 1.0);
}
"""

var _rect: TextureRect
var _mat: ShaderMaterial
var _feed: CameraFeed
var _tex_a: CameraTexture
var _tex_b: CameraTexture
var _wait := 0.0
var _live := false
var _checked_orientation := false
var _ok_timer := 0.0

func _ready() -> void:
	layer = -1
	var shader := Shader.new()
	shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_rect = TextureRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# tiny real texture so the rect always draws (the shader supplies the camera image)
	_rect.texture = ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGB8))
	add_child(_rect)
	set_process(false)

func start() -> void:
	if OS.get_name() == "Android":
		if not OS.request_permission("android.permission.CAMERA"):
			get_tree().on_request_permissions_result.connect(_on_permission, CONNECT_ONE_SHOT)
			return
	_begin()

func _on_permission(permission: String, granted: bool) -> void:
	if permission == "android.permission.CAMERA":
		if granted:
			_begin()
		else:
			failed.emit("Camera permission denied")

func _begin() -> void:
	CameraServer.monitoring_feeds = true
	CameraServer.camera_feed_added.connect(func(_id: int): _pick_feed())
	_pick_feed()
	_wait = 0.0
	set_process(true)

func _pick_feed() -> void:
	if _feed != null:
		return
	var feeds := CameraServer.feeds()
	if feeds.is_empty():
		return
	var chosen: CameraFeed = feeds[0]
	for f in feeds:
		if f.get_position() == 2:  # FEED_BACK
			chosen = f
			break
	_feed = chosen
	_feed.feed_is_active = true
	var dtype := _feed.get_datatype()   # 0 none, 1 RGB, 2 YCbCr, 3 YCbCr sep, 4 external
	_tex_a = CameraTexture.new()
	_tex_a.camera_feed_id = _feed.get_id()
	match dtype:
		2:
			_tex_a.which_feed = CameraServer.FEED_YCBCR_IMAGE
			_mat.set_shader_parameter("mode", 1)
		3:
			_tex_a.which_feed = CameraServer.FEED_Y_IMAGE
			_tex_b = CameraTexture.new()
			_tex_b.camera_feed_id = _feed.get_id()
			_tex_b.which_feed = CameraServer.FEED_CBCR_IMAGE
			_mat.set_shader_parameter("mode", 2)
			_mat.set_shader_parameter("tex_b", _tex_b)
		_:
			_tex_a.which_feed = CameraServer.FEED_RGBA_IMAGE
			_mat.set_shader_parameter("mode", 0)
	_mat.set_shader_parameter("tex_a", _tex_a)

func _process(delta: float) -> void:
	_wait += delta
	if _feed == null:
		if _wait > 4.0:
			set_process(false)
			failed.emit("No camera found")
		return
	var sz := _tex_a.get_size()
	if sz.x > 4.0 and sz.y > 4.0:
		if not _live:
			_live = true
			started.emit()
		_fit(sz)
	elif _wait > 6.0 and not _live:
		set_process(false)
		failed.emit("Camera gave no image")

## Rotate + "cover" crop so the feed fills a landscape screen without stretching.
func _fit(img: Vector2) -> void:
	var view := get_viewport().get_visible_rect().size
	var rot := 0
	var eff := img
	# landscape screen but portrait image -> rotate 90 degrees
	if view.x > view.y and img.y > img.x:
		rot = 1
		eff = Vector2(img.y, img.x)
	var screen_aspect := view.x / view.y
	var img_aspect := eff.x / eff.y
	var scale := Vector2.ONE
	if img_aspect > screen_aspect:
		scale.x = screen_aspect / img_aspect
	else:
		scale.y = img_aspect / screen_aspect
	_mat.set_shader_parameter("rot", rot)
	_mat.set_shader_parameter("uv_scale", scale)
	if _feed.get_position() == 1:  # front camera: mirror
		_mat.set_shader_parameter("flip_x", true)

func stop() -> void:
	if _feed != null:
		_feed.feed_is_active = false
	CameraServer.monitoring_feeds = false
