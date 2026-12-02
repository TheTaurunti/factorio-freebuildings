-- =============
-- Load Settings
-- =============

RECIPE_TIME = 0.01
ITEM_OUTPUT_AND_STACK_MULT = settings.startup["FreeBuildings-item-mult"].value
MAKE_MODULES_FREE = settings.startup["FreeBuildings-include-modules"].value
INGREDIENT_BREAKDOWN = settings.startup["FreeBuildings-recipe-breakdown"].value

-- ===========================================
-- Blacklisting & Forcing Item/Recipe Freebies
-- ===========================================

Item_Blacklist = {
  ["land-mine"] = true,
  ["logistic-robot"] = true,
  ["construction-robot"] = true
}

Item_Forcelist = {
  ["artillery-wagon"] = true
}

Recipe_Blacklist = {
  -- as of 2026-12-02 this is only used by Space Exploration...
  -- ... and it's only purpose for THAT mod is to improve the ...
  -- ... user experience and avoid them looking at a recipe ...
  -- ... that takes no inputs and provides no outputs in every assembler.
}

-- Part of the forcelist implementation operates under the
-- ... assumption that listed recipes have only one result.
-- >> Make sure to edit the recipe inside the compatibility 
-- ... file to comply with this assumption.
Recipe_ForceList = {
  ["rail"] = true
}


local blacklist_groups = {
  "solar-panel",
  "accumulator",

  "car",
  "spider-vehicle"
}
for _, group in ipairs(blacklist_groups) do
  for _, thing in pairs(data.raw[group]) do
    Item_Blacklist[thing.name] = true
  end
end


local whitelist_groups = {
  "locomotive",
  "cargo-wagon",
  "fluid-wagon"
}
for _, group in ipairs(whitelist_groups) do
  for _, thing in pairs(data.raw[group]) do
    Item_Forcelist[thing.name] = true
  end
end

-- =================
-- Utility Functions
-- =================

require("utils")

-- ==========
-- Mod Compat
-- ==========
-- NOTE: Mods which do recycling are handled after main script execution.
-- >> This field is available NOW so that mods which add 1 or 2 bad recipes can simply add them.
Recipes_To_Set_No_Output = {}
Recipes_To_Skip_Breakdown = {}
Items_To_Skip_Breakdown = {}

Mult_Item_Stack_Size(data.raw["rail-planner"]["rail"])

require("compatibility.A_Total_Automization_Infantry_Edition")
require("compatibility.elevated-rails")
require("compatibility.IndustrialRevolution3")
require("compatibility.LunarLandings")
require("compatibility.space-age")
require("compatibility.space-exploration")
require("compatibility.wayward-seas")

-- ============
-- Script Setup
-- ============
-- Gathering information on what items should be free to craft.

local items_to_be_free = {}
local item_check_groups = {
  "item",
  "item-with-entity-data"
}

for _, group in ipairs(item_check_groups) do
  for _, thing in pairs(data.raw[group]) do
    if (
          Item_Forcelist[thing.name]
          or (thing.place_result and not Item_Blacklist[thing.name] and not thing.plant_result)
        )
    then
      items_to_be_free[thing.name] = true
      Mult_Item_Stack_Size(thing)
    end
  end
end

-- Considering modules, for the startup setting.
if (MAKE_MODULES_FREE)
then
  for _, module in pairs(data.raw["module"]) do
    items_to_be_free[module.name] = true
    Mult_Item_Stack_Size(module)
  end
end


-- =====================
-- Script Main Execution
-- =====================

-- Prep for breakdown feature
Item_Made_Free_Ingredients = {}

-- Checking all non-recycling recipes
local recipes = data.raw["recipe"]
for _, recipe in pairs(recipes) do
  -- "Not a blacklisted recipe"
  -- and "does not have defined categories"
  -- or "has defined categories but the first one is not recycling"
  -- >> probably should check all categories but... usually people don't put multiple here.
  if (not Recipe_Blacklist[recipe.name] and (not recipe.categories or recipe.categories[1] ~= "recycling")) 
  then
    -- As a default, can assume that we try to interpret as the iterated result
    local result, overwrite_recipe_results = Get_Forced_Or_Free_Recipe_Result(recipe, Recipe_ForceList, items_to_be_free)

    local result_name = nil
    local result_amount = nil
    if (result)
    then
      result_name = result.name
      result_amount = result.amount or 1 -- "result.amount" is an optional field :/
    end

    if (result_name)
    then
      -- I can use this command to write to the log file.
      -- log("")
      -- log("Working with recipe: \"" .. recipe.name .. "\"")
      -- log("Result name: " .. result_name)
      -- if (result_amount)
      -- then
      --   log("Result Amount: " .. tostring(result_amount))
      -- else
      --   log("No result amount found...")
      -- end

      local breakdown_ingreds = {}
      for _, ingredient in ipairs(recipe.ingredients) do
        -- Blocks circular breakdown scenarios
        if (ingredient.name ~= result_name)
        then
          local new_ingredient = table.deepcopy(ingredient)
          new_ingredient.amount = new_ingredient.amount / result_amount
          table.insert(breakdown_ingreds, new_ingredient)
        end
      end

      if (#breakdown_ingreds > 0)
      then
        Item_Made_Free_Ingredients[result_name] = breakdown_ingreds
      end

      -- This is a sign to set only result as the free thing
      if (overwrite_recipe_results)
      then
        recipe.results = { result }
      end

      Make_Recipe_Free(recipe)
      Mult_Recipe_Output(recipe)
    end
  end
end


-- ======================================
-- Script Cleanup - Recycling & Breakdown
-- ======================================

require("compatibility.quality")

-- Prevent free resources from recipes that recycle stuff
-- > Anything where you had to remove the output
for _, recipe in pairs(recipes) do
  if (Recipes_To_Set_No_Output[recipe.name])
  then
    recipe.results = {}
    Recipes_To_Skip_Breakdown[recipe.name] = true
  end
end

-- Maintain "real" costs of research and other non-placeable things...
-- ... by breaking down those free things into component parts in all recipes...
-- ... that would otherwise include them as an ingredient.
if (INGREDIENT_BREAKDOWN)
then
  for _, recipe in pairs(recipes) do
    if (not Recipes_To_Skip_Breakdown[recipe.name])
    then
      Breakdown_Recipe_Ingredients(recipe)
    end
  end
end
