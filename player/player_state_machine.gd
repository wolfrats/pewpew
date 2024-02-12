extends Node
class_name StateMachine

@export var current_state: State

#func _ready():
	#for i in get_children():
		#if i is State:
			#

func _physics_process(delta):
	if (current_state != null && current_state.next_state != null):
		switch_states(current_state.next_state)
	if (current_state != null):
		current_state._state_process(delta)

func switch_states(state: State):
	if (current_state != null):
		current_state._on_exit()
		current_state.next_state = null
	current_state = state
	current_state._on_enter()

func _input(event):
	if (current_state != null):
		current_state._state_input(event)
