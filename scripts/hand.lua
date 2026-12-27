--[[
	Part of the 'Belt Rows' mod.

	See LICENSE.txt in the root mod folder for licensing details.
--]]
-- What the player holds. With a width of 1 it is a normal belt. Otherwise the belts stay in the
-- inventory and the hand holds a planner, a blueprint of one row, so that the game shows the
-- complete row at the cursor.
local geometry = require("scripts.geometry")

local hand = { MIN = 1, MAX = 32 }

local PLANNER = "belt-rows-planner"

function hand.init()
  storage.players = storage.players or {}
end

function hand.get_state(player_index)
  local state = storage.players[player_index]
  if not state then
    state = { width = hand.MIN }
    storage.players[player_index] = state
  end
  return state
end

function hand.remove_player(player_index)
  storage.players[player_index] = nil
end

function hand.holds_planner(player)
  local stack = player.cursor_stack
  return stack ~= nil and stack.valid_for_read and stack.name == PLANNER
end

-- The transport belt in the hand, or nil: { name, item, quality, ghost }
local function held_belt(player)
  local stack, item, quality = player.cursor_stack, nil, nil
  local ghost = false
  if stack and stack.valid_for_read then
    item, quality = stack.prototype, stack.quality.name
  elseif player.cursor_ghost then
    item, quality, ghost = player.cursor_ghost.name, player.cursor_ghost.quality, true
    item = type(item) == "string" and prototypes.item[item] or item
    quality = type(quality) == "string" and quality or quality and quality.name or "normal"
  end
  local entity = item and item.place_result
  if entity and entity.type == "transport-belt" then
    return { name = entity.name, item = item.name, quality = quality, ghost = ghost }
  end
end

-- True if belts are free, as in the editor.
function hand.is_free(player)
  return player.cheat_mode or player.controller_type == defines.controllers.editor
end

function hand.count_belts(player, belt)
  local inventory = player.get_main_inventory()
  return inventory and inventory.get_item_count({ name = belt.item, quality = belt.quality }) or 0
end

-- The label is drawn at the cursor: width and belts in the inventory.
function hand.update_label(player, state)
  if not hand.holds_planner(player) then
    return
  end
  local label = tostring(state.width)
  if not (state.belt.ghost or hand.is_free(player)) then
    label = label .. " / " .. hand.count_belts(player, state.belt)
  end
  if player.cursor_stack.label ~= label then
    player.cursor_stack.label = label
  end
end

-- The entity that stands for the belt in the planner, see prototypes/previews.lua.
function hand.preview_name(belt)
  local name = "belt-rows-preview-" .. belt.name
  return prototypes.entity[name] and name or nil
end

local function fill_planner(player, state)
  local first, last = geometry.lanes(state.width)
  local name = hand.preview_name(state.belt) or state.belt.name
  local entities = {}
  for lane = first, last do
    entities[#entities + 1] = {
      entity_number = #entities + 1,
      name = name,
      quality = state.belt.quality,
      position = { lane + 0.5, 0.5 },
      direction = defines.direction.north,
    }
  end
  player.cursor_stack.set_blueprint_entities(entities)
  hand.update_label(player, state)
end

local function take_planner(player, state, belt)
  -- Moves the belts to the inventory. They stay in the hand if there is no space.
  if not player.clear_cursor() or not player.cursor_stack then
    return
  end
  state.belt, state.last, state.turn = belt, nil, nil
  player.cursor_stack.set_stack({ name = PLANNER })
  player.cursor_stack_temporary = true
  fill_planner(player, state)
end

-- Replace belts in the hand by the planner. Not while a window is open, because then the player
-- may want to put the belts somewhere.
function hand.update(player, window_closed)
  local state = hand.get_state(player.index)
  if state.width == 1 or not window_closed and (player.opened_self or player.opened) then
    return
  end
  local belt = held_belt(player)
  if belt then
    take_planner(player, state, belt)
  end
end

function hand.change_width(player, step)
  local state = hand.get_state(player.index)
  local planner = hand.holds_planner(player)
  if not (planner or held_belt(player)) then
    return
  end
  state.width = math.max(hand.MIN, math.min(hand.MAX, state.width + step))
  if not planner then
    hand.update(player)
  elseif state.width > 1 then
    state.last, state.turn = nil, nil
    fill_planner(player, state)
  else
    player.clear_cursor()
    if state.belt.ghost then
      player.cursor_ghost = { name = state.belt.item, quality = state.belt.quality }
    else
      player.pipette(prototypes.item[state.belt.item], state.belt.quality, true)
    end
  end
  player.clear_local_flying_texts()
  player.create_local_flying_text({ text = { "belt-rows.width", state.width }, create_at_cursor = true })
end

return hand
