extends Node

var ShaderManager: ShaderManagerClass


func _init() -> void:
	ShaderManager = ShaderManagerClass.new()
	Localisation.load_openvic_text()
