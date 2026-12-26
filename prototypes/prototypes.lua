--[[
	Part of the 'Belt Rows' mod.

	See LICENSE.txt in the root mod folder for licensing details.
--]]
-- Linked to the controls of the base game, so that the keys are the same as for concrete.
data:extend({
  {
    type = "custom-input",
    name = "belt-rows-wider",
    key_sequence = "",
    linked_game_control = "larger-terrain-building-area",
  },
  {
    type = "custom-input",
    name = "belt-rows-narrower",
    key_sequence = "",
    linked_game_control = "smaller-terrain-building-area",
  },
})

-- These only tell the mod that the player pressed a build button.
for _, control in pairs({ "build", "build-ghost", "super-forced-build" }) do
  data:extend({
    { type = "custom-input", name = "belt-rows-" .. control, key_sequence = "", linked_game_control = control },
  })
end

-- What the player holds while the width is greater than 1. It is a blueprint, because only
-- blueprints show several entities at the cursor. It exists nowhere but in the hand.
local planner = table.deepcopy(data.raw["blueprint"]["blueprint"])
planner.name = "belt-rows-planner"
planner.localised_name = { "item-name.belt-rows-planner" }
planner.localised_description = nil
planner.flags = { "only-in-cursor", "not-stackable", "spawnable" }
planner.hidden = true
planner.draw_label_for_cursor_render = true
data:extend({ planner })
