--[[
	Part of the 'Belt Rows' mod.

	See LICENSE.txt in the root mod folder for licensing details.
--]]
local hand = require("scripts.hand")
local builder = require("scripts.builder")

script.on_init(hand.init)
script.on_configuration_changed(hand.init)

script.on_event("belt-rows-wider", function(event)
  hand.change_width(game.get_player(event.player_index), 1)
end)

script.on_event("belt-rows-narrower", function(event)
  hand.change_width(game.get_player(event.player_index), -1)
end)

script.on_event(defines.events.on_player_cursor_stack_changed, function(event)
  hand.update(game.get_player(event.player_index))
end)

script.on_event(defines.events.on_gui_closed, function(event)
  hand.update(game.get_player(event.player_index), true)
end)

script.on_event({ "belt-rows-build", "belt-rows-build-ghost", "belt-rows-super-forced-build" }, builder.on_press)
script.on_event(defines.events.on_pre_build, builder.on_pre_build)
script.on_event(defines.events.on_built_entity, builder.on_built_entity)
script.on_event(defines.events.on_tick, builder.on_tick)

script.on_event(defines.events.on_player_removed, function(event)
  hand.remove_player(event.player_index)
end)
