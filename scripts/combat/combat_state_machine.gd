class_name CombatStateMachine
extends RefCounted
## Small explicit FSM for the player. Player, SkillManager and AttackResolver
## never poke a bare state variable directly: transitions go through here and
## listeners (HUD/rig/test probes) receive state_changed.

signal state_changed(previous: int, current: int)

var state: int = GameConstants.PlayerState.IDLE
var last_change_time: float = 0.0
var transition_log: Array[int] = []


func transition(to: int) -> bool:
	if state == to:
		return false
	if state == GameConstants.PlayerState.DEAD:
		return false
	var previous := state
	state = to
	last_change_time = Time.get_ticks_usec() / 1_000_000.0
	transition_log.append(to)
	if transition_log.size() > 64:
		transition_log.pop_front()
	state_changed.emit(previous, to)
	return true


func can_start_action() -> bool:
	return state == GameConstants.PlayerState.IDLE or state == GameConstants.PlayerState.MOVE


func is_dead() -> bool:
	return state == GameConstants.PlayerState.DEAD
