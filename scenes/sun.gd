extends DirectionalLight3D

func _ready():
	if OS.has_feature("web"):
		light_energy = 0.2
