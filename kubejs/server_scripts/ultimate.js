
ServerEvents.recipes(event => {

    const targets = [
        'create:crimsite',
        'create:asurine',
        'create:veridium',
        'create:ochrum',
        'create:scorchia'
    ];

    const modId = 'create_ultimate_factory';

    let totalRemoved = 0;

    targets.forEach(item => {

        // Only remove recipes belonging to Create: Ultimate Factory
        const filter = {
            mod: modId,
            output: item
        };

        const count = event.countRecipes(filter);

        event.remove(filter);

        totalRemoved += count;

        console.log(
            `[Pantarei] ${item}: removed ${count} Ultimate Factory recipes`
        );
    });

    console.log(
        `[Pantarei] Total Ultimate Factory recipes removed: ${totalRemoved}`
    );

});
