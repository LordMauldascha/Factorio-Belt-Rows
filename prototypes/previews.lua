--[[
	Part of the 'Belt Rows' mod.

	See LICENSE.txt in the root mod folder for licensing details.
--]]
-- For every transport belt an entity that looks like it, only used to show the row at the
-- cursor. Players never get to build it.
-- The game does not let blueprints replace belts without a modifier key, and all belts have to
-- collide with each other. These entities are no belts and do not collide with belts, so that
-- rows can upgrade, turn and cross them. They still turn red on buildings, trees, cliffs, rails
-- and water.
local MASK = { layers = { is_object = true, rail = true, doodad = true } }

-- The first frame of a straight belt, cut out of the sprite sheet of the belt.
local function straight_belt(animation, row)
  if animation.layers then
    local layers = {}
    for _, layer in pairs(animation.layers) do
      local sprite = straight_belt(layer, row)
      if not sprite then
        return
      end
      layers[#layers + 1] = sprite
    end
    return { layers = layers }
  end
  local size = type(animation.size) == "number" and { animation.size, animation.size } or animation.size or {}
  local width, height = animation.width or size[1], animation.height or size[2]
  if not (animation.filename and width and height) then
    return
  end
  local frames = animation.frame_count or 1
  local line_length = animation.line_length or 0
  local lines = line_length > 0 and math.ceil(frames / line_length) or 1
  return {
    filename = animation.filename,
    priority = "extra-high",
    width = width,
    height = height,
    x = animation.x or 0,
    y = (animation.y or 0) + (row - 1) * lines * height,
    scale = animation.scale,
    shift = animation.shift,
    tint = animation.tint,
    blend_mode = animation.blend_mode,
    draw_as_glow = animation.draw_as_glow,
    draw_as_light = animation.draw_as_light,
  }
end

local function pictures(belt)
  local set = belt.belt_animation_set
  local animation = set and set.animation_set
  if not animation then
    return
  end
  local result = {
    north = straight_belt(animation, set.north_index or 3),
    east = straight_belt(animation, set.east_index or 1),
    south = straight_belt(animation, set.south_index or 4),
    west = straight_belt(animation, set.west_index or 2),
  }
  return result.north and result
end

local previews = {}
for name, belt in pairs(data.raw["transport-belt"]) do
  local picture = pictures(belt)
  local item = data.raw["item"][name] and name or belt.minable and belt.minable.result
  if picture and item then
    previews[#previews + 1] = {
      type = "simple-entity-with-owner",
      name = "belt-rows-preview-" .. name,
      localised_name = belt.localised_name or { "entity-name." .. name },
      icon = belt.icon,
      icon_size = belt.icon_size,
      icons = belt.icons,
      flags = { "placeable-neutral", "player-creation", "not-on-map" },
      hidden = true,
      hidden_in_factoriopedia = true,
      placeable_by = { item = item, count = 1 },
      collision_box = belt.collision_box,
      selection_box = belt.selection_box,
      collision_mask = MASK,
      tile_buildability_rules = belt.tile_buildability_rules,
      surface_conditions = belt.surface_conditions,
      render_layer = "transport-belt",
      picture = picture,
    }
  end
end
if #previews > 0 then
  data:extend(previews)
end
