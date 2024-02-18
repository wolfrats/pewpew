class_name ChartReader

static var cache = {}

static func read_chart_file(filename: String) -> Variant:
	if filename in cache:
		return cache[filename].duplicate(true)
		
	var list: Array = []
	var data: Dictionary = {}
	
	if not FileAccess.file_exists(filename):
		print("DOES NOT EXIST?!?!")
		return list
	var file = FileAccess.open(filename, FileAccess.READ)
	
	var step: String = "" 
	
	while file.get_position() < file.get_length():
		var line: String = file.get_line()
		if line.begins_with("["):
			var header = line.split("[")[1].split("]")[0]
			match header:
				"Song":
					step = "m"
					data[step] = {}
				"SyncTrack":
					step = "s"
					data[step] = {}
				"ExpertSingle":
					step = "n"
					data[step] = {}
		elif line.contains(" = "):
			var split = line.split(" = ")
			var prop = split[0].strip_edges()
			var value = split[1].strip_edges()
			if step == "s":
				split = value.split(" ")
				prop = split[0]
				value = split[1]
				data[step][prop] = value
			else:
				data[step][prop] = value
				
	var notes = data["n"].keys().map(func(x): return int(x))
	var tempoconversion = float(data["m"]["Resolution"]) * float(data["s"]["B"]) / 1000.0 / 60.0
	
	notes.sort()
	for note in notes:
		var color = int(data["n"][str(note)].split(" ")[1]) + 1
		list.append({"t": (float(note) / tempoconversion), "c": color})
	
	list.reverse()
	cache[filename] = list.duplicate(true)
	return list
