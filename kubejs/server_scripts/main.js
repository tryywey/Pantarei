const ENCHANT_ID = 'create_sa:chunk_eater'

ServerEvents.tags('enchantment', event => {
  event.removeAllTagsFrom(ENCHANT_ID)
  event.remove('minecraft:in_enchanting_table', ENCHANT_ID)
  event.remove('minecraft:tradeable', ENCHANT_ID)
  event.remove('minecraft:on_random_loot', ENCHANT_ID)
  event.remove('minecraft:treasure', ENCHANT_ID)
  event.remove('minecraft:non_treasure', ENCHANT_ID)
})

ServerEvents.generateData('after_mods', event => {
  event.json('create_sa:enchantment/chunk_eater', {
    description: {
      translate: 'enchantment.create_sa.chunk_eater'
    },
    supported_items: [],
    weight: 1,
    max_level: 1,
    min_cost: { base: 999, per_level_above_first: 999 },
    max_cost: { base: 999, per_level_above_first: 999 },
    anvil_cost: 999,
    slots: []
  })
})