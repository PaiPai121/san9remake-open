class_name San9MoviePlayer
extends Control
## Actual supplied movie data and source415680 mouse-release skip semantics.
## Modern presentation/audio clock; Windows renderer/output sync is unverified.
signal finished(skipped: bool)
signal failed(error: int)
const Movies=preload("res://scripts/original/movie_data.gd")
var data:=Movies.new()
var decoder: RefCounted
var sound: AudioStreamPlayer
var display: TextureRect
var movie_id: int=-1
var playing: bool=false
var position_usec: int=0
var last_error: Error=OK
var _started_usec: int=0
var _duration_usec: int=0
var _next_time_usec: int=0
var _next_rgb:=PackedByteArray()
var _video_eof: bool=false
var _sound_enabled: bool=false
var _size:=Vector2i.ZERO
var _texture: ImageTexture

func open(id: int,bgm_enabled: bool) -> Error:
	assert(not playing and decoder==null)
	var error: Error=data.load_original()
	if error!=OK:return error
	var video:=data.open_video(id)
	if int(video["error"])!=OK:return int(video["error"]) as Error
	decoder=video["decoder"]
	var audio:=data.open_audio(id)
	if int(audio["error"])!=OK:close_original();return int(audio["error"]) as Error
	movie_id=id;_sound_enabled=bgm_enabled
	_size=Vector2i(decoder.width(),decoder.height())
	_duration_usec=decoder.duration_usec()
	error=_read_next_frame()
	if error!=OK:close_original();return error
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	queue_redraw()
	display=TextureRect.new();add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	display.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	display.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sound=AudioStreamPlayer.new();add_child(sound)
	sound.stream=audio["stream"]
	#KoeiMPEG100016F0 starts muted; BGM-enabled restores volume after100ms.
	sound.volume_db=-100.0
	playing=true;last_error=OK;position_usec=0
	_started_usec=Time.get_ticks_usec()
	error=present_at(0)
	if error!=OK:close_original();return error
	sound.play()
	return OK

func _draw() -> void:
	if playing:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)

func _read_next_frame() -> Error:
	var result: int=decoder.next_frame()
	if result<0:return ERR_FILE_CORRUPT
	_video_eof=result==0
	if not _video_eof:
		_next_time_usec=decoder.time_usec();_next_rgb=decoder.rgb24()
	return OK

func present_at(elapsed_usec: int) -> Error:
	#Use source PTS, retain the last visible frame through the source audio tail.
	assert(playing and elapsed_usec>=position_usec)
	position_usec=elapsed_usec
	var visible_rgb:=PackedByteArray()
	while not _video_eof and _next_time_usec<=position_usec:
		visible_rgb=_next_rgb
		var error: Error=_read_next_frame()
		if error!=OK:last_error=error;return error
	if not visible_rgb.is_empty():
		var image:=Image.create_from_data(_size.x,_size.y,false,Image.FORMAT_RGB8,visible_rgb)
		if _texture==null:_texture=ImageTexture.create_from_image(image);display.texture=_texture
		else:_texture.update(image)
	if _sound_enabled and position_usec>=100000:sound.volume_db=0.0
	if _video_eof and position_usec>=_duration_usec:_complete(false)
	return OK

func _process(_delta: float) -> void:
	if not playing:return
	var error: Error=present_at(Time.get_ticks_usec()-_started_usec)
	if error!=OK:close_original();failed.emit(error)

func forward_original_input(event: InputEvent) -> void:
	#415680 skips non-logo movies on202/203,205/206,208/209 only.
	#Keyboard messages are forwarded by the source default window procedure.
	if not playing or movie_id==0:return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE] and (not event.pressed or event.double_click):_complete(true)

func _gui_input(event: InputEvent) -> void:
	forward_original_input(event)
	accept_event()

func _complete(skipped: bool) -> void:
	if not playing:return
	close_original()
	finished.emit(skipped)

func close_original() -> void:
	playing=false
	if sound!=null:sound.stop();sound.stream=null
	if decoder!=null:decoder.close_source();decoder=null
	_next_rgb.clear()

func _exit_tree() -> void:close_original()
