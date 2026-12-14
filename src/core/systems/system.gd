@abstract
class_name System
extends RefCounted
## Game logic run once per simulation tick, after the tick's commands, in the fixed
## order Simulation registers systems. Systems hold no game state of their own:
## everything lives in GameState so it is saved and replicated.


## Advances `state` by one tick and returns the resulting events.
@abstract func tick(state: GameState) -> Array[GameEvent]
