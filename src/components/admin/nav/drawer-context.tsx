'use client';

/** Lets the topbar open the navigation drawer without owning its state. */
import * as React from 'react';

const DrawerContext = React.createContext<(open: boolean) => void>(() => undefined);

export function SidebarDrawerProvider({
  onOpenChange,
  children,
}: {
  onOpenChange: (open: boolean) => void;
  children: React.ReactNode;
}) {
  return <DrawerContext.Provider value={onOpenChange}>{children}</DrawerContext.Provider>;
}

export function useSidebarDrawer() {
  return React.useContext(DrawerContext);
}
