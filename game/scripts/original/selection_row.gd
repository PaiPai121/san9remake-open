class_name San9SelectionRow
extends RefCounted
## Original570A00 byte formatter. Entity text must come from original+24
## semantics; this never substitutes a Unicode/dictionary field rendering.
var metadata: Dictionary={}
var _texts


func load_original(texts) -> Error:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
	if not parsed is Dictionary or not parsed.has("selection_dialogs"):return ERR_FILE_UNRECOGNIZED
	metadata=parsed["selection_dialogs"]["entity_metadata"]
	_texts=texts
	return OK


func column_metadata(kind: String,column_id: int) -> PackedByteArray:
	var table: Dictionary=metadata[kind]
	assert(column_id>=0 and column_id<int(table["count"]))
	var raw: PackedByteArray=String(table["bytes_hex"]).hex_decode()
	return raw.slice(column_id*12,column_id*12+12)


func format_row(kind: String,columns: PackedByteArray,original_value_bytes: Array) -> Dictionary:
	#570A00 traverses current original column view and appends native CString
	#results in order. Source Entity+24 getters remain the required boundary.
	assert(columns.size()==original_value_bytes.size())
	var output:=PackedByteArray()
	for index in range(columns.size()):
		var record:=column_metadata(kind,columns[index])
		var header: Dictionary=_texts.literal_message(record.decode_u32(4))
		if not header["resolved"]:return {"resolved":false,"error":"Original PK column label is unresolved","message_id":record.decode_u32(4)}
		output.append_array(format_column(record.decode_u32(8),header["display_bytes"],original_value_bytes[index],index==0))
	output.append(0)
	return {"resolved":true,"raw":output,"native_entry":"570A00","kind":kind,"columns":columns}


static func format_column(encoded_width: int,header_raw: PackedByteArray,value_raw: PackedByteArray,first: bool) -> PackedByteArray:
	assert(header_raw.find(0)>=0 and value_raw.find(0)>=0)
	var minimum: int=encoded_width&255
	var alignment: int=0 if first else ((encoded_width>>8)&255)
	var width: int=effective_column_width(encoded_width,header_raw,first)
	var measured: int=max_byte_width(value_raw)
	var output:=PackedByteArray()
	if measured>width:
		#61FFFC is "%*c ", with character'*': one right-aligned star,
		#not repeated stars, followed by the format's literal trailing space.
		output.resize(width-1)
		output.fill(32)
		output.append(42)
		output.append(32)
		return output
	var value:=PackedByteArray()
	var remaining: int=width-minimum
	var leading: int=int(remaining/2)
	match alignment:
		0:
			value=value_raw.slice(0,value_raw.find(0))
			leading=0
			remaining=width-measured
		1:
			value=value_raw.slice(0,value_raw.find(0))
			leading=width-measured
		2:
			value=value_raw.slice(0,value_raw.find(0))
			leading+=int((minimum-measured)/2)
			remaining=width-measured
	var trailing: int=maxi(remaining-leading,0)+1
	if alignment==2 and trailing+leading>=2:
		var spaces: int=trailing+leading
		leading=int(spaces/2)
		trailing=spaces-leading
	if leading>0:
		output.resize(leading)
		output.fill(32) #620008 "%*c%s" with native character0x20.
	output.append_array(value)
	var tail:=PackedByteArray()
	tail.resize(trailing)
	tail.fill(32) #620004 "%*c", width>=1, native character0x20.
	output.append_array(tail)
	return output


static func effective_column_width(encoded_width: int,header_raw: PackedByteArray,first: bool) -> int:
	#570A00 width before formatting: original4469C0 CString byte length,
	#minimum2-byte caption gap and the original center-parity adjustment.
	var header_length: int=header_raw.find(0)
	var minimum: int=encoded_width&255
	var width: int=maxi(minimum,header_length)
	if width-header_length<2:width=header_length+2
	if not first and ((encoded_width>>8)&255)==2 and width>minimum and (width-minimum)&1:width+=1
	return width


func row_width_bound(kind: String,columns: PackedByteArray) -> Dictionary:
	#Visible source-cell upper bound, without synthesizing entity text.
	#For right alignment the original keeps width-minimum as its remaining
	#space count, so a value wider than minimum can exceed width+1 cells.
	var cells:=0
	for index in columns.size():
		var record:=column_metadata(kind,columns[index])
		var heading: Dictionary=_texts.literal_message(record.decode_u32(4))
		if not heading["resolved"]:return heading
		var alignment: int=0 if index==0 else ((record.decode_u32(8)>>8)&255)
		if alignment>2:return {"resolved":false,"error":"Native row alignment beyond proven width bound"}
		var width: int=effective_column_width(record.decode_u32(8),heading["display_bytes"],index==0)
		cells+=width+1+(maxi(width-int(record.decode_u32(8)&255),0) if alignment==1 else 0)
	return {"resolved":true,"byte_cells":cells,"width":cells*8,"font_enum":1,"source_entry":"570A00/56C660"}


static func max_byte_width(raw: PackedByteArray) -> int:
	#Original5BBB40(strip=1), not rendered glyph/Unicode codepoint count.
	var maximum:=0
	var current:=0
	var cursor:=0
	while cursor<raw.size() and raw[cursor]!=0:
		if raw[cursor]==10:
			maximum=maxi(maximum,current)
			current=0
		elif raw[cursor]==27:
			while cursor<raw.size() and not raw[cursor] in [98,115,117,109]:cursor+=1
			assert(cursor<raw.size())
		else:current+=1
		cursor+=1
	return maxi(maximum,current)
