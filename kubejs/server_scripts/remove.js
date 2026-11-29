ServerEvents.recipes(event => {
    // Xóa theo ID (chính xác)
    event.remove({ id: 'waterframes:frame' });
    event.remove({ id: 'waterframes:tv' });
    event.remove({ id: 'waterframes:tv_box' });
    event.remove({ id: 'waterframes:big_tv' });

    // KHÔNG dùng event.remove({ type: 'waterframes:projector' }) 
    // vì 'type' ở đây là loại công thức (ví dụ 'minecraft:crafting_shaped') chứ không phải tên item.
    // Nếu muốn xóa projector, hãy dùng output hoặc id như trên.
});