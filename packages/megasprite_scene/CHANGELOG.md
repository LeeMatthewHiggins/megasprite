## Unreleased

- Group compatible instances across a whole pass with `SceneBatcher.reorderPages`, preserving overlap order. Use `groupIndependent` for independent atlas tiles.

## 0.1.0

- Draw a stack of square atlas slices with `SceneStack`. Choose linear or nearest-neighbour filtering and reuse the model across frames.
- Share one `StackProjection` between slices, textured panels and ground picking. `StackPanel` skips back faces and edge-on views.
- Group compatible draws with `SceneBatcher` while keeping touching and overlapping items in painter order.
