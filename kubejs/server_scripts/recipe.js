ServerEvents.recipes(event => {
    // ---- XÓA CÔNG THỨC MẶC ĐỊNH ----
    // Cách 1: xóa theo ID (an toàn nhất)
//     event.remove({ id: 'waterframes:projector' });

    // Nếu không biết ID, có thể xóa theo output nhưng phải làm TRƯỚC KHI thêm mới
    // event.remove({ output: 'waterframes:projector' });

    // ---- THÊM CÔNG THỨC MỚI ----
    event.shaped(
//         Item.of('waterframes:projector', 1), // đầu ra
        [
            'ABA',
            'ACA', // hình dạng 3x3
            'ADA'
        ],
        {
            A: 'minecraft:netherite_scrap',
            B: 'minecraft:nether_star',
            C: 'powergrid:electrical_gizmo',
            D: 'vista:hollow_cassette'
        }
    );
});