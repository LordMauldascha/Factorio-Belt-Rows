--[[
	Part of the 'Belt Rows' mod.

	See LICENSE.txt in the root mod folder for licensing details.
--]]
-- Pure geometry. Lanes are numbered across the belt direction: 0 is the middle of the row,
-- positive lanes are to its right and negative lanes to its left.
local geometry = {}

local FORWARD = {
  [defines.direction.north] = { x = 0, y = -1 },
  [defines.direction.east] = { x = 1, y = 0 },
  [defines.direction.south] = { x = 0, y = 1 },
  [defines.direction.west] = { x = -1, y = 0 },
}

function geometry.is_supported(direction)
  return FORWARD[direction] ~= nil
end

-- First and last lane. With an even width the additional lane is on the right.
function geometry.lanes(width)
  return -math.floor((width - 1) / 2), math.floor(width / 2)
end

-- The tile `along` tiles ahead of the origin on the given lane.
function geometry.tile(origin, direction, along, lane)
  local forward = FORWARD[direction]
  return {
    x = origin.x + along * forward.x - lane * forward.y,
    y = origin.y + along * forward.y + lane * forward.x,
  }
end

-- The inverse of geometry.tile. Returns along, lane.
function geometry.relative(origin, direction, position)
  local forward = FORWARD[direction]
  local x, y = position.x - origin.x, position.y - origin.y
  return x * forward.x + y * forward.y, y * forward.x - x * forward.y
end

-- The tile of lane 0 for a mouse position, matching where the game shows the blueprint.
function geometry.middle(mouse, direction, width)
  local middle = { x = math.floor(mouse.x) + 0.5, y = math.floor(mouse.y) + 0.5 }
  if width % 2 == 0 then
    local forward = FORWARD[direction]
    if forward.x == 0 then
      middle.x = math.floor(mouse.x + 0.5) + 0.5 * forward.y
    else
      middle.y = math.floor(mouse.y + 0.5) - 0.5 * forward.x
    end
  end
  return middle
end

-- 1 for a right turn, -1 for a left turn, nil if it is no turn.
function geometry.turn(from, to)
  local difference = (to - from) % 16
  return difference == 4 and 1 or difference == 12 and -1 or nil
end

return geometry
