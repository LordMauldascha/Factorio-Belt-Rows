-- Run with: factorio_test.py test MOD_DIR .tests/rows.lua
local N, E, S, W = defines.direction.north, defines.direction.east, defines.direction.south, defines.direction.west
local BELT = "transport-belt"

local function me()
  return game.get_player(1)
end

local function state()
  return storage.players[1]
end

local function count(filter)
  filter = filter or {}
  filter.name = filter.name or BELT
  return me().surface.count_entities_filtered(filter)
end

local function belt_at(x, y)
  return me().surface.find_entities_filtered({ position = { x, y }, name = BELT })[1]
end

local function direction_at(x, y)
  local belt = belt_at(x, y)
  return belt and belt.direction
end

local function key(name, times)
  for _ = 1, times or 1 do
    TEST.fire(name, { input_name = name })
  end
end

-- Hold the belts in the hand first, so that the mod exchanges them for the planner.
local function give(items, width, belt)
  belt = belt or BELT
  me().cursor_stack.clear()
  me().get_main_inventory().clear()
  state().width = width
  if items > 0 then
    me().cursor_stack.set_stack({ name = belt, count = math.min(items, 100) })
  end
  if items > 100 then
    me().get_main_inventory().insert({ name = belt, count = items - 100 })
  end
  TEST.fire("on_player_cursor_stack_changed")
end

local function items()
  local stack = me().cursor_stack
  return me().get_main_inventory().get_item_count(BELT) + (stack.valid_for_read and stack.name == BELT and stack.count or 0)
end

local function holds()
  local stack = me().cursor_stack
  return stack.valid_for_read and stack.name or "nothing"
end
local function clean()
  for _, entity in pairs(me().surface.find_entities()) do
    if entity.type ~= "character" then
      entity.destroy()
    end
  end
  local stack = me().undo_redo_stack
  while stack.get_undo_item_count() > 0 do
    stack.remove_undo_item(1)
  end
  while stack.get_redo_item_count() > 0 do
    stack.remove_redo_item(1)
  end
end

-- build_from_cursor cannot set created_by_moving, so add it to the event.
local moving = false
local on_pre_build = script.get_event_handler(defines.events.on_pre_build)
script.on_event(defines.events.on_pre_build, function(event)
  event.created_by_moving = moving
  on_pre_build(event)
end)

-- The game plays its own sound whenever it places something from the planner.
local placed_by_game = 0
local on_built_entity = script.get_event_handler(defines.events.on_built_entity)
script.on_event(defines.events.on_built_entity, function(event)
  if holds() == "belt-rows-planner" then
    placed_by_game = placed_by_game + 1
  end
  on_built_entity(event)
end)
-- x and y are the position of the mouse
local function place(x, y, direction, drag, mode)
  builder.on_tick() -- as if every click happened in a tick of its own
  moving = drag or false
  me().build_from_cursor({ position = { x, y }, direction = direction, build_mode = mode })
  moving = false
end

local function ghosts()
  return count({ name = "entity-ghost" })
end

-- Follow a belt to its end and return the last position and the number of belts.
local function follow(x, y)
  local belt, length = belt_at(x, y), 1
  while belt and belt.belt_neighbours.outputs[1] and length < 500 do
    belt, length = belt.belt_neighbours.outputs[1], length + 1
  end
  return belt and belt.position, length
end

TEST.step(1, function()
  TEST.character()
  local player = me()
  local surface = game.create_surface("test", { width = 300, height = 300 })
  surface.generate_with_lab_tiles = true
  surface.request_to_generate_chunks({ 0, 0 }, 4)
  surface.force_generate_chunk_requests()
  player.teleport({ 0, 0 }, surface)
  player.force.chart(surface, { { -100, -100 }, { 100, 100 } })
  key("belt-rows-wider")
  TEST.check("empty hand: width unchanged", state().width, 1)
end)

-- The hand
TEST.step(60, function()
  clean()
  give(150, 1)
  TEST.check("width 1: normal belt", holds(), BELT)
  key("belt-rows-narrower")
  TEST.check("minimum", state().width, 1)
  place(0.5, 5.5, N)
  TEST.check("width 1: one belt", count(), 1)
  key("belt-rows-wider", 4)
  TEST.check("wider: planner", holds(), "belt-rows-planner")
  TEST.check("wider: belts in the inventory", items(), 149)
  TEST.check("planner shows the row", #me().cursor_stack.get_blueprint_entities(), 5)
  TEST.check("label", me().cursor_stack.label, "5 / 149")
  key("belt-rows-wider", 40)
  TEST.check("maximum", state().width, 32)
  TEST.check("planner shows 32 belts", #me().cursor_stack.get_blueprint_entities(), 32)
  key("belt-rows-narrower", 40)
  TEST.check("back to 1: normal belt", holds(), BELT)
  TEST.check("back to 1: no belt lost", items(), 149)

  key("belt-rows-wider")
  me().clear_cursor()
  TEST.check("cleared: hand empty", holds(), "nothing")
  TEST.check("cleared: no planner left", me().get_main_inventory().get_item_count("belt-rows-planner"), 0)
  TEST.check("cleared: no belt lost", items(), 149)

  me().opened = defines.gui_type.controller
  me().cursor_stack.set_stack({ name = BELT, count = 10 })
  TEST.fire("on_player_cursor_stack_changed")
  TEST.check("inventory open: belts stay in the hand", holds(), BELT)
  me().opened = nil
  TEST.fire("on_gui_closed", { gui_type = defines.gui_type.controller })
  TEST.check("inventory closed: planner", holds(), "belt-rows-planner")

  me().cursor_stack.set_stack({ name = "iron-chest", count = 5 })
  TEST.fire("on_player_cursor_stack_changed")
  key("belt-rows-wider")
  TEST.check("other item: width unchanged", state().width, 2)
  place(0.5, -5.5, N)
  TEST.check("other items build normally", count({ name = "iron-chest" }), 1)
end)

TEST.step(1, function()
  for value = 2, 32 do
    clean()
    give(1000, value)
    place(0.5, 5.5, N)
    if count() ~= value or items() ~= 1000 - value or ghosts() ~= 0 then
      TEST.check("width " .. value, count() .. "/" .. items() .. "/" .. ghosts(), value .. "/" .. 1000 - value .. "/0")
    end
  end

  clean()
  give(3, 5)
  place(0.5, 5.5, N)
  TEST.check("too few items: builds what is there", count(), 3)
  TEST.check("too few items: none left", items(), 0)
  TEST.check("too few items: no ghosts", ghosts(), 0)


  clean()
  give(100, 5)
  place(0.5, 40.5, N)
  TEST.check("out of reach: nothing", count() + ghosts(), 0)
end)

-- Straight drag, fast mouse, obstacles
TEST.step(1, function()
  clean()
  give(1000, 5)
  local surface = me().surface
  surface.create_entity({ name = "iron-chest", position = { 2.5, 3.5 }, force = "player" })
  surface.create_entity({ name = BELT, position = { 1.5, 1.5 }, direction = E, force = "player" })
  surface.create_entity({ name = BELT, position = { 1.5, 0.5 }, direction = N, force = "player" })
  place(0.5, 5.5, N)
  place(1.5, 2.5, N, true)
  place(0.5, 0.5, N, true)
  TEST.check("drag: 6 rows of 5 without the chest", count(), 29)
  TEST.check("drag: chest is still there", count({ name = "iron-chest" }), 1)
  TEST.check("drag: crossing belt is kept", direction_at(1.5, 1.5), E)
  TEST.check("drag: items", items(), 1000 - 27)
  place(0.5, 3.5, N, true)
  TEST.check("moving back builds nothing", count(), 29)

  clean()
  give(1000, 5)
  place(0.5, 5.5, N)
  place(0.5, 1.5, N)
  TEST.check("two clicks: two rows", count(), 10)

  place(0.5, 1.5, S)
  TEST.check("click rotates the row", direction_at(2.5, 1.5), S)
  TEST.check("click rotates the row: items", items(), 990)

  -- A click on a red preview raises no event, only the button press.
  clean()
  give(1000, 5)
  place(0.5, 5.5, N)
  TEST.fire("belt-rows-build", { cursor_position = { x = 0.5, y = -2.5 } })
  place(0.5, -4.5, N, true)
  TEST.check("new drag after a blocked click", count(), 5 + 3 * 5)
  TEST.check("new drag: nothing in between", belt_at(0.5, 1.5), nil)
end)
-- Turns: every lane must be one continuous belt that keeps its place in the row.
local function test_turn(value, from, to, rotate_in_place)
  clean()
  give(4000, value)
  local v = { [N] = { 0, -1 }, [E] = { 1, 0 }, [S] = { 0, 1 }, [W] = { -1, 0 } }
  local f, t = v[from], v[to]
  local before, after = value + 2, value + 2
  me().character_build_distance_bonus = 50 -- the player would walk along
  -- The mouse position for a middle belt: with an even width it is on the edge of the tile.
  local function at(x, y, direction, drag)
    local d = v[direction]
    local shift = value % 2 == 0 and 0.5 or 0
    place(x - d[2] * shift, y + d[1] * shift, direction, drag)
  end
  for i = before, 0, -1 do
    at(0.5 - f[1] * i, 0.5 - f[2] * i, from, i < before)
  end
  if rotate_in_place then
    at(0.5, 0.5, to)
  end
  for i = 1, after do
    at(0.5 + t[1] * i, 0.5 + t[2] * i, to, true)
  end
  local first, last = -math.floor((value - 1) / 2), math.floor(value / 2)
  local good, used = 0, 0
  for lane = first, last do
    local x, y = 0.5 - f[1] * before - lane * f[2], 0.5 - f[2] * before + lane * f[1]
    local finish, length = follow(x, y)
    used = used + length
    if finish and finish.x == 0.5 + t[1] * after - lane * t[2] and finish.y == 0.5 + t[2] * after + lane * t[1] then
      good = good + 1
    end
  end
  local label = "turn " .. value .. " wide, " .. from .. " to " .. to .. (rotate_in_place and ", in place" or "")
  TEST.check(label .. ": connected lanes", good, value)
  TEST.check(label .. ": no stray belts", count(), used)
  me().character_build_distance_bonus = 0
  TEST.check(label .. ": items", items(), 4000 - count())
end

TEST.step(1, function()
  for _, in_place in pairs({ true, false }) do
    for _, turn in pairs({ { N, E }, { N, W }, { E, S }, { S, E }, { W, N } }) do
      test_turn(5, turn[1], turn[2], in_place)
      test_turn(4, turn[1], turn[2], in_place)
    end
  end
  test_turn(2, E, N, true)
  test_turn(32, N, E, true)
  test_turn(32, N, W, false)
end)

-- Ghosts, upgrades, undo
TEST.step(1, function()
  clean()
  give(1000, 5)
  me().surface.create_entity({ name = "tree-01", position = { 1.5, 5.5 } })
  place(0.5, 5.5, N, false, defines.build_mode.forced)
  TEST.check("forced: ghosts", ghosts(), 5)
  TEST.check("forced: tree is marked", count({ name = "tree-01", to_be_deconstructed = true }), 1)
  TEST.check("forced: costs nothing", items(), 1000)
  place(0.5, 5.5, N, false, defines.build_mode.forced)
  TEST.check("forced twice: no more ghosts", ghosts(), 5)
  clean()
  place(0.5, 5.5, N, false, defines.build_mode.forced)
  place(0.5, 5.5, N)
  TEST.check("belts replace ghosts", count() .. "/" .. ghosts(), "5/0")

  clean()
  local forced = defines.build_mode.forced
  for y = 5.5, 0.5, -1 do
    place(0.5, y, N, y < 5.5, forced)
  end
  for x = 1.5, 8.5 do
    place(x, 0.5, E, true, forced)
  end
  TEST.check("ghosts in a turn", ghosts(), 5 * 6 + 5 * 8)
  local corner = me().surface.find_entities_filtered({ position = { -1.5, -1.5 }, name = "entity-ghost" })[1]
  TEST.check("ghosts in a turn: outer corner", corner and corner.direction, E)

  clean()
  give(1000, 5)
  place(0.5, 5.5, N)
  give(50, 5, "fast-transport-belt")
  place(0.5, 5.5, N, false, forced)
  TEST.check("forced upgrade is ordered", #me().surface.find_entities_filtered({ to_be_upgraded = true }), 5)

  clean()
  give(0, 1)
  me().cursor_ghost = { name = BELT, quality = "normal" }
  key("belt-rows-wider", 5)
  TEST.check("ghost in hand: planner", holds(), "belt-rows-planner")
  place(0.5, 5.5, N)
  TEST.check("ghost in hand: row of ghosts", ghosts(), 6)
  key("belt-rows-narrower", 5)
  TEST.check("ghost in hand: back to a ghost", me().cursor_ghost ~= nil, true)
  me().cursor_ghost = nil

  clean()
  give(1000, 5)
  place(0.5, 5.5, N)
  give(50, 5, "fast-transport-belt")
  place(0.5, 5.5, N)
  TEST.check("upgrade", count({ name = "fast-transport-belt" }), 5)
  TEST.check("upgrade: old belts are gone", count(), 0)
  TEST.check("upgrade: old belts are returned", items(), 5)

  clean()
  give(1000, 5)
  place(0.5, 5.5, N)
  place(0.5, 4.5, N, true)
  place(0.5, -3.5, N)
  me().undo_redo_stack.undo()
end)

TEST.step(5, function()
  local function remaining()
    return count() - #me().surface.find_entities_filtered({ name = BELT, to_be_deconstructed = true })
  end
  TEST.check("undo removes the last click", remaining(), 10)
  me().undo_redo_stack.undo()
  TEST.check("undo removes the drag", remaining(), 0)
  me().undo_redo_stack.redo()
  TEST.check("redo", remaining() + ghosts(), 10)
end)

-- The game must have nothing to place, or it plays the build sound for every mouse movement.
TEST.step(1, function()
  TEST.check("the game itself placed nothing so far", placed_by_game, 0)
  clean()
  give(5, 5)
  place(0.5, 5.5, N)
  place(0.5, 4.5, N, true)
  place(0.5, 4.5, N, true)
  TEST.check("no belts left: the game placed nothing", placed_by_game, 0)
  TEST.check("no belts left: one row", count(), 5)
end)

TEST.step(2, function()
  TEST.check("placeholders are gone", count({ name = "belt-rows-preview-transport-belt" }), 0)
end)
-- A normal blueprint is not touched
TEST.step(1, function()
  clean()
  me().cursor_stack.clear()
  me().cursor_stack.set_stack({ name = "blueprint" })
  me().cursor_stack.set_blueprint_entities({ { entity_number = 1, name = BELT, position = { 0.5, 0.5 }, direction = N } })
  place(0.5, 5.5, N)
  TEST.check("normal blueprint", ghosts(), 1)

  clean()
  me().cursor_stack.clear()
  me().set_controller({ type = defines.controllers.god })
  me().teleport({ 0, 0 }, "test")
  give(50, 5)
  place(0.5, 5.5, N)
  TEST.check("without a character", count(), 5)
end)