class_name San9MovieData
extends RefCounted
##414BC0 source binding plus the exact supplied compressed video/decoded audio.
##The native decoder is modern; no Windows binary executes in the product.
const ROOT: String="res://assets/original/movies/"
const SOURCE_PE: String="d20794aeff67301ec2bf8c3becb1e9944c68c6c0588fbfd4bf04e8597f0e5028"
var metadata: Dictionary={}

func load_original() -> Error:
	metadata=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"index.json"))
	if int(metadata["format_version"])!=1 or metadata["source_executable_sha256"]!=SOURCE_PE:return ERR_FILE_CORRUPT
	return OK

func open_video(movie_id: int) -> Dictionary:
	if movie_id<0 or movie_id>=38:return {"error":ERR_INVALID_PARAMETER}
	var source: Dictionary=metadata["entries"][movie_id]
	if source["payload"]==null:return {"error":ERR_UNAVAILABLE,"source_member":source["source_member"]}
	var raw:=FileAccess.get_file_as_bytes(ROOT+source["payload"])
	if raw.size()!=int(source["source_bytes"]) or _sha(raw)!=source["source_sha256"]:return {"error":ERR_FILE_CORRUPT}
	var status: int=GDExtensionManager.load_extension("res://native/san9_movie_video.gdextension")
	if status not in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] or not ClassDB.class_exists("San9MovieVideo"):return {"error":ERR_UNAVAILABLE,"field":"Current native video decoder"}
	var decoder: RefCounted=ClassDB.instantiate("San9MovieVideo")
	if not decoder.open_source(raw):return {"error":ERR_FILE_CORRUPT,"field":"Original compressed video stream"}
	return {"error":OK,"decoder":decoder,"source":source}

func open_audio(movie_id: int) -> Dictionary:
	if movie_id<0 or movie_id>=38:return {"error":ERR_INVALID_PARAMETER}
	var source: Dictionary=metadata["entries"][movie_id]
	if not source.has("audio"):return {"error":ERR_UNAVAILABLE,"source_member":source["source_member"]}
	var audio: Dictionary=source["audio"]
	var raw:=FileAccess.get_file_as_bytes(ROOT+audio["payload"])
	if raw.size()!=int(audio["bytes"]) or _sha(raw)!=audio["sha256"] or audio["source_movie_sha256"]!=source["source_sha256"]:return {"error":ERR_FILE_CORRUPT}
	if audio["sample_format"]=="mp3":
		var compressed:=AudioStreamMP3.new()
		compressed.data=raw
		return {"error":OK,"stream":compressed,"start_usec":int(audio["start_usec"])}
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=int(audio["sample_rate"]);stream.stereo=int(audio["channels"])==2
	stream.data=raw
	return {"error":OK,"stream":stream,"start_usec":int(audio["start_usec"]),"sample_frames":int(audio["frames"])}

static func _sha(raw: PackedByteArray) -> String:
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(raw)
	return hash.finish().hex_encode()
