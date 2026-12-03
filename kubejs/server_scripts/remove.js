const REMOVED_ITEMS = [
  'create_sa:andesite_jetpack_chestplate',
  'create_sa:copper_jetpack_chestplate'
]

ServerEvents.recipes(event => {
  REMOVED_ITEMS.forEach(id => {
    event.remove({ output: id })
  })
})

ServerEvents.tags('item', event => {
  REMOVED_ITEMS.forEach(id => {
    event.removeAllTagsFrom(id)
  })
})