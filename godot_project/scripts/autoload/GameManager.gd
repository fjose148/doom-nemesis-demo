extends Node

signal player_health_changed(current_hp: int, max_hp: int)
signal weapon_fired(hit_enemy: bool, weapon_name: String)
signal enemy_killed(enemy_type: String)
signal director_decision_received(decision: Dictionary)
signal wave_completed(wave_number: int)

var player_hp: int = 100
var max_hp: int = 100
var shots_fired: int = 0
var shots_hit: int = 0
var kills_count: int = 0
var current_wave: int = 1

func register_shot(hit: bool, weapon: String) -> void:
	shots_fired += 1
	if hit:
		shots_hit += 1
	weapon_fired.emit(hit, weapon)

func register_kill(enemy_type: String) -> void:
	kills_count += 1
	enemy_killed.emit(enemy_type)

func get_accuracy() -> float:
	if shots_fired == 0:
		return 0.0
	return float(shots_hit) / float(shots_fired)
