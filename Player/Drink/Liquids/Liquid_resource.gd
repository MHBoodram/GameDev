extends Resource
class_name Liquid

@export var sprite: Texture2D
@export var outside_Sprite: Texture2D
@export var alchol: bool = false
@export var id: String = "gin"
@export var liquid_size = 50
@export var liquid_color : Color = Color(1.0, 1.0, 1.0, 1.0)
@export var buoyancy: float = -1.0
@export var viscosity: float = -1.0
@export var price_per_cup_percent: float = -1.0
