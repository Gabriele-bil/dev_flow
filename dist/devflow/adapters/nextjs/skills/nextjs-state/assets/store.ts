import { create } from 'zustand';

interface __Name__State {
  open: boolean;
  setOpen: (open: boolean) => void;
}

export const use__Name__Store = create<__Name__State>()((set) => ({
  open: false,
  setOpen: (open) => set({ open }),
}));
