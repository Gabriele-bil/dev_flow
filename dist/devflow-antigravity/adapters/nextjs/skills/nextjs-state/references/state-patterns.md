# Next.js State with Zustand — project patterns

Loaded on demand from `../SKILL.md`. Middleware options change between minors: check current Zustand docs with Context7 before using one not shown here.

## Base store

```ts
// lib/stores/ui-store.ts
import { create } from 'zustand'

interface UIState {
  sidebarOpen: boolean
  toggleSidebar: () => void
}

export const useUIStore = create<UIState>()((set) => ({
  sidebarOpen: true,
  toggleSidebar: () => set((s) => ({ sidebarOpen: !s.sidebarOpen })),
}))
```

## Multi-value selector

```ts
import { useShallow } from 'zustand/shallow'

const { sidebarOpen, toggleSidebar } = useUIStore(
  useShallow((s) => ({ sidebarOpen: s.sidebarOpen, toggleSidebar: s.toggleSidebar })),
)
```

## Persist

```ts
import { persist } from 'zustand/middleware'

export const useCartStore = create<CartState>()(
  persist((set) => ({ items: [], addItem: (item) => set((s) => ({ items: [...s.items, item] })) }), {
    name: 'cart',
  }),
)
```

`skipHydration: true` + manual `await useCartStore.persist.rehydrate()` in a client effect — `rehydrate()` returns a `Promise<void>` since Zustand 5.1 (async storage and `migrate` may be async too).

## Test reset

```ts
beforeEach(() => {
  useCartStore.setState(useCartStore.getInitialState(), true)
})
```
