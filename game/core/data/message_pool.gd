extends RefCounted
## Main-thread dialogue shares the verified files, never the VM or its random state.
## Each record read seeks to its own offset. Failed loads leave metadata empty.

static var source := San9TextData.new()


static func ensure_loaded() -> Error:
	if source.metadata.is_empty():
		return source.load_bundle()
	return OK
