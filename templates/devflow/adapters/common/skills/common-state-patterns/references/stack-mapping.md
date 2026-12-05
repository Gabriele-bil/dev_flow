# Cross-Stack State Mapping (`common-state-patterns`)

Reference decision tree and equivalent container primitives across DevFlow adapters. On stack-specific API details, the adapter state skill wins.

## Choosing a State Scope

```text
Used by one component?            → local state (Angular `signal()`/`computed()`, React `useState`, Flutter StatefulWidget)
Shared by parent + ≤2 levels down → lift to parent, pass down
Shared by distant components?     → feature store (scoped to feature route/subtree)
Needed app-wide (session, theme)? → global store
```

Smallest scope that satisfies the requirement. Over-scoping = coupling.

## Shared Mental Model

| Concept | Riverpod 3 (codegen) | NgRx Signal Store | Zustand 5 |
| --- | --- | --- | --- |
| Container | `@riverpod class UserNotifier` → `userProvider` (`Notifier` suffix stripped) | `signalStore(withState(…))` | `create<State>()((set) => …)` |
| Read | `ref.watch(userProvider)`; `ref.read` in callbacks | `store.name()` | `useUserStore((s) => s.name)` |
| Mutate | `ref.read(userProvider.notifier).method()` | `withMethods` + `patchState` | action calling `set` |
| Derived | `provider.select(…)` / functional `@riverpod` | `withComputed` | selector; `useShallow` for multi-field |
| Async | `AsyncNotifier` → `AsyncValue`; check `ref.mounted` after `await` | `rxMethod` / `resource()` | async action + `set` (loading/error fields) |
| Global scope | `ProviderScope` at root | `signalStore({ providedIn: 'root' }, …)` | module-level `create` |
| Feature scope | nested `ProviderScope` / overrides | component or route `providers: [Store]` | `createStore` + React context + `useStore` |
| Test | `ProviderContainer.test(overrides: […])` | `TestBed.inject(Store)` | real store, reset to `getInitialState()` per test |
