ServerEvents.recipes(event => {
  event.remove({ mod: 'createaddition' })
  event.custom({ type: 'create:pressing', ingredients: [{ item: 'minecraft:bamboo' }], results: [{ id: 'createaddition:straw', count: 1 }] })
})
