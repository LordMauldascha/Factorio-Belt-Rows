--[[
	Part of the 'Belt Rows' mod.

	See LICENSE.txt in the root mod folder for licensing details.
--]]
-- Builds rows of belts when the player builds with the planner.
--
-- While the mouse button is held, the game raises on_pre_build for every movement of the mouse.
-- The belts are built there. The game then creates no ghosts where a belt already stands, and
-- the remaining ghosts are removed in on_built_entity.
local geometry = require("scripts.geometry")
local hand = require("scripts.hand")

local builder = {}

local BELT_TYPES = { "transport-belt", "underground-belt", "splitter", "lane-splitter", "loader", "loader-1x1", "linked-belt" }
local OBSTACLES = { "tree", "simple-entity" } -- marked for deconstruction by forced building
local MAX_ROWS = 100 -- rows to catch up with a fast mouse

-- Belts and ghosts of belts at a position: is the wanted one there, and is it another kind of
-- belt or a belt in another direction?
local function inspect(job, position, direction, replaceable)
  local surface, exists, foreign = job.surface, false, false
  local function look(entity, name, type)
    if type ~= "transport-belt" then
      foreign = true
    elseif entity.direction ~= direction then
      foreign = foreign or entity.direction ~= replaceable
    elseif name == job.belt.name and entity.quality.name == job.belt.quality then
      exists = true
    elseif job.ghosts and entity.type == "transport-belt" and entity.to_be_upgraded() then
      local target, quality = entity.get_upgrade_target()
      exists = target.name == job.belt.name and quality.name == job.belt.quality
    end
  end
  for _, entity in pairs(surface.find_entities_filtered({ position = position, type = BELT_TYPES })) do
    look(entity, entity.name, entity.type)
  end
  if job.ghosts then
    for _, ghost in pairs(surface.find_entities_filtered({ position = position, ghost_type = BELT_TYPES, force = job.force })) do
      look(ghost, ghost.ghost_name, ghost.ghost_type)
    end
  end
  return exists, foreign
end

-- All belts of one drag form one undo step.
local function undo_index(job)
  local index = job.state.undo_open and job.player.undo_redo_stack.get_undo_item_count() > 0 and 1 or 0
  job.state.undo_open = true
  return index
end

local function create_ghost(job, position, direction)
  local belt = job.surface.find_entities_filtered({ position = position, type = "transport-belt", force = job.force })[1]
  if belt then
    belt.direction = direction
    if belt.name ~= job.belt.name or belt.quality.name ~= job.belt.quality then
      belt.order_upgrade({
        target = { name = job.belt.name, quality = job.belt.quality },
        force = job.force,
        player = job.player,
        undo_index = undo_index(job),
      })
    end
    return belt
  end
  for _, ghost in pairs(job.surface.find_entities_filtered({ position = position, ghost_type = "transport-belt", force = job.force })) do
    ghost.destroy()
  end
  local place = {
    name = job.belt.name,
    position = position,
    direction = direction,
    force = job.force,
    build_check_type = job.forced and defines.build_check_type.blueprint_ghost or defines.build_check_type.manual_ghost,
    forced = job.forced,
  }
  if not job.surface.can_place_entity(place) then
    return
  end
  if job.forced then
    for _, entity in pairs(job.surface.find_entities_filtered({ position = position, radius = 0.4, type = OBSTACLES })) do
      entity.order_deconstruction(job.force, job.player, undo_index(job))
    end
  end
  return job.surface.create_entity({
    name = "entity-ghost",
    inner_name = job.belt.name,
    quality = job.belt.quality,
    position = position,
    direction = direction,
    force = job.force,
    player = job.player,
    undo_index = undo_index(job),
    raise_built = true,
  })
end

local function create_belt(job, position, direction)
  local place = {
    name = job.belt.name,
    position = position,
    direction = direction,
    force = job.force,
    build_check_type = defines.build_check_type.manual,
  }
  if job.available < 1 or not (job.surface.can_place_entity(place) or job.surface.can_fast_replace(place)) then
    return
  end
  -- Pay first, because a replaced belt goes to the inventory.
  if not job.free then
    job.player.get_main_inventory().remove({ name = job.belt.item, quality = job.belt.quality, count = 1 })
  end
  local entity = job.surface.create_entity({
    name = job.belt.name,
    quality = job.belt.quality,
    position = position,
    direction = direction,
    force = job.force,
    player = job.player,
    fast_replace = true,
    undo_index = undo_index(job),
    raise_built = true,
  })
  if not job.free then
    if not entity then
      job.player.get_main_inventory().insert({ name = job.belt.item, quality = job.belt.quality, count = 1 })
    end
    job.available = hand.count_belts(job.player, job.belt)
  end
  return entity
end

local function build(job, position, direction, replaceable)
  local exists, foreign = inspect(job, position, direction, replaceable)
  -- Do not drag over belts that run in another direction, or over undergrounds and splitters.
  if exists or foreign and job.protect then
    return
  end
  if (job.ghosts and create_ghost or create_belt)(job, position, direction) then
    job.built = job.built + 1
  end
end

local function build_row(job, middle, direction)
  local turn = job.state.turn
  if turn and geometry.relative(turn.position, direction, middle) <= turn.length then
    return -- already built together with the turn
  end
  local first, last = geometry.lanes(job.state.width)
  for lane = first, last do
    build(job, geometry.tile(middle, direction, 0, lane), direction)
  end
end

-- Lead every lane around the corner. The lanes on the outside go straight on for a while, the
-- lanes on the inside turn earlier, so that no lane crosses another one.
-- `missing` is the number of rows between the last row and the pivot.
local function build_turn(job, pivot, from, to, side, missing)
  local first, last = geometry.lanes(job.state.width)
  local length = side == 1 and last or -first
  for lane = first, last do
    local corner = side * lane -- relative to the pivot, along the new direction
    for along = 1 - missing, -corner - 1 do
      build(job, geometry.tile(pivot, from, along, lane), from)
    end
    for along = corner, length do
      build(job, geometry.tile(pivot, to, along, lane), to, from)
    end
  end
  job.state.turn = { position = pivot, length = length }
end

-- The pivot if the new row continues the last one around a corner: position, side, missing rows
local function find_turn(job, last, middle, direction)
  local side = geometry.turn(last.direction, direction)
  if not side then
    return
  end
  local along = geometry.relative(last.position, direction, middle)
  local missing = geometry.relative(last.position, last.direction, middle)
  local width = job.state.width
  if job.moving then
    if along < 0 or math.abs(missing) > MAX_ROWS then
      return
    end
  elseif along < 0 or along > width or math.abs(missing) > width then
    return -- a new click somewhere else
  end
  return geometry.tile(last.position, last.direction, missing, 0), side, missing
end

local function build_to(job, middle, direction)
  local state, last = job.state, job.state.last
  local pivot, side, missing
  if last then
    pivot, side, missing = find_turn(job, last, middle, direction)
  end

  if pivot then
    job.protect = true
    build_turn(job, pivot, last.direction, direction, side, missing)
    last = { position = pivot, direction = direction }
  elseif not (last and job.moving and last.direction == direction) then
    state.turn = nil
    build_row(job, middle, direction)
    state.last = { position = middle, direction = direction }
    return
  end

  -- Stay in line and build every row on the way.
  local along = geometry.relative(last.position, direction, middle)
  along = math.max(-MAX_ROWS, math.min(MAX_ROWS, along))
  local built = job.built
  for step = along < 0 and -1 or 1, along, along < 0 and -1 or 1 do
    build_row(job, geometry.tile(last.position, direction, step, 0), direction)
  end
  if along < 0 and job.built == built then
    along = 0 -- moving back over the own rows: the end stays where it is
  end
  state.last = { position = geometry.tile(last.position, direction, along, 0), direction = direction }
end

-- The game adds undo steps for its ghosts, which are gone by now. Remove them, so that the
-- belts of the drag end up in the same step.
local function drop_empty_undo_steps(player, state)
  local stack = player.undo_redo_stack
  while state.ghosts_removed and stack.get_undo_item_count() > 0 do
    for _, action in pairs(stack.get_undo_item(1)) do
      if action.type ~= "built-entity" or action.target then
        state.ghosts_removed = nil
        return
      end
    end
    stack.remove_undo_item(1)
  end
  state.ghosts_removed = nil
end

local function same_row(a, b)
  return a and a.x == b.x and a.y == b.y and a.direction == b.direction
end

local function build_at(player, state, event, mouse, direction, moving)
  local middle = geometry.middle(mouse, direction, state.width)
  local target = { x = middle.x, y = middle.y, direction = direction }
  if moving and same_row(state.target, target) then
    return -- the mouse is still on the same tile
  end

  local surface = player.surface
  local forced = event.build_mode ~= defines.build_mode.normal
  local ghosts = forced or state.belt.ghost or surface.platform ~= nil
    or player.controller_type == defines.controllers.remote
  if not ghosts and player.character then
    -- Like a single belt: only the middle has to be in reach.
    local dx, dy = middle.x - player.position.x, middle.y - player.position.y
    if dx * dx + dy * dy > player.build_distance ^ 2 then
      return
    end
  end
  state.target = target

  local free = hand.is_free(player)
  local job = {
    player = player,
    state = state,
    surface = surface,
    force = player.force,
    belt = state.belt,
    moving = moving,
    protect = event.created_by_moving,
    forced = forced,
    ghosts = ghosts,
    free = free,
    available = free and math.huge or hand.count_belts(player, state.belt),
    built = 0,
  }
  if state.last_surface ~= surface.index then
    state.last, state.turn, state.last_surface = nil, nil, surface.index
  end
  build_to(job, middle, direction)
  if job.built > 0 then
    player.play_sound({ path = "entity-build/" .. state.belt.name })
    hand.update_label(player, state)
  end
end

-- The build button was pressed. The game raises no on_pre_build while the preview is red, so
-- this is the only reliable sign that a new drag begins.
function builder.on_press(event)
  local player = game.get_player(event.player_index)
  if hand.holds_planner(player) then
    hand.get_state(player.index).press = event.cursor_position
  end
end

-- After on_pre_build the game places the planner itself, with a sound, for every movement of the
-- mouse. It skips entities that already exist, so put them there until the next tick.
local function add_placeholders(player, state, mouse, direction)
  local name = hand.preview_name(state.belt)
  if not name then
    return
  end
  local middle = geometry.middle(mouse, direction, state.width)
  local first, last = geometry.lanes(state.width)
  storage.placeholders = storage.placeholders or {}
  for lane = first, last do
    storage.placeholders[#storage.placeholders + 1] = player.surface.create_entity({
      name = name,
      quality = state.belt.quality,
      position = geometry.tile(middle, direction, 0, lane),
      direction = direction,
      force = player.force,
      create_build_effect_smoke = false,
    })
  end
end

function builder.on_tick()
  if storage.placeholders then
    for _, entity in pairs(storage.placeholders) do
      if entity.valid then
        entity.destroy()
      end
    end
    storage.placeholders = nil
  end
end

function builder.on_pre_build(event)
  local player = game.get_player(event.player_index)
  if not hand.holds_planner(player) then
    return
  end
  local state = hand.get_state(player.index)
  local direction = event.direction
  if event.flip_vertical then
    direction = (direction + 8) % 16
  end
  if not (state.belt and geometry.is_supported(direction)) then
    return
  end

  add_placeholders(player, state, event.position, direction)
  drop_empty_undo_steps(player, state)
  local press = state.press
  state.press = nil
  if not event.created_by_moving then
    state.undo_open = false
    build_at(player, state, event, event.position, direction, false)
    return
  end
  if press then
    state.undo_open = false
    state.target = nil
    build_at(player, state, event, press, direction, false)
  end
  build_at(player, state, event, event.position, direction, true)
end

-- Ghosts that the game itself creates from the planner. The own ones do not raise this event.
function builder.on_built_entity(event)
  local entity = event.entity
  local player = game.get_player(event.player_index)
  if entity.valid and entity.type == "entity-ghost" and hand.holds_planner(player) then
    entity.destroy()
    hand.get_state(player.index).ghosts_removed = true
  end
end

return builder