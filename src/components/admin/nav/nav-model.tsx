'use client';

/**
 * @fileOverview The product's navigation model for the resizable sidebar.
 *
 * Groups the existing routes, keeps the role scoping and per-school hidden
 * modules the app already had, and maps live ledger signals onto counts. The
 * panel itself knows nothing about Shule Altra; this file is the only place
 * that does.
 */

import * as React from 'react';
import {
  Banknote,
  BedDouble,
  Bus,
  CalendarDays,
  ChartNoAxesCombined,
  ClipboardCheck,
  FileBarChart2,
  FileClock,
  GraduationCap,
  LayoutDashboard,
  LifeBuoy,
  Mails,
  PackageSearch,
  Palette,
  Settings2,
  Users,
  UtensilsCrossed,
  type LucideIcon,
  Bot,
} from 'lucide-react';
import type { NavRow, NavSection } from '@/components/admin/nav/resizable-sidebar';

export type ModuleCounts = {
  students?: number;
  attendance?: number;
  finance?: number;
  communications?: number;
  reports?: number;
  audit?: number;
};

type Group = { label: string; items: Array<Omit<NavRow, 'icon'> & { module: string; icon: LucideIcon }> };

const GROUPS: Group[] = [
  {
    label: 'Command',
    items: [
      { id: 'dashboard', module: 'dashboard', label: 'Command deck', hint: 'Live overview', href: '/dashboard', icon: LayoutDashboard },
      { id: 'analytics', module: 'analytics', label: 'Analytics', hint: 'Trends & forecasts', href: '/dashboard/analytics', icon: ChartNoAxesCombined },
      { id: 'communications', module: 'communications', label: 'Communications', hint: 'Guardian & staff email', href: '/dashboard/communications', icon: Mails },
    ],
  },
  {
    label: 'Academic operations',
    items: [
      { id: 'students', module: 'students', label: 'Students', hint: 'Enrolment & records', href: '/dashboard/students', icon: Users },
      { id: 'attendance', module: 'attendance', label: 'Attendance', hint: 'Presence register', href: '/dashboard/attendance', icon: ClipboardCheck },
      { id: 'academics', module: 'academics', label: 'Academics', hint: 'Scores & grading', href: '/dashboard/academics', icon: GraduationCap },
      { id: 'timetable', module: 'timetable', label: 'Timetable', hint: 'Period planner', href: '/dashboard/timetable', icon: CalendarDays },
    ],
  },
  {
    label: 'Revenue & resources',
    items: [
      { id: 'finance', module: 'finance', label: 'Finance', hint: 'Fees & reconciliation', href: '/dashboard/finance', icon: Banknote },
      { id: 'canteen', module: 'canteen', label: 'Canteen', hint: 'Cards & baskets', href: '/dashboard/canteen', icon: UtensilsCrossed },
      { id: 'assets', module: 'assets', label: 'Inventory', hint: 'Assets & stock', href: '/dashboard/assets', icon: PackageSearch },
    ],
  },
  {
    label: 'Campus logistics',
    items: [
      { id: 'transport', module: 'transport', label: 'Transport', hint: 'Routes & fleet', href: '/dashboard/transport', icon: Bus },
      { id: 'hostel', module: 'hostel', label: 'Hostel', hint: 'Wings & occupancy', href: '/dashboard/hostel', icon: BedDouble },
    ],
  },
  {
    label: 'Intelligence & system',
    items: [
      { id: 'ai-tools', module: 'ai-tools', label: 'Shule Guide', hint: 'Ask, or speak', href: '/dashboard/ai-tools', icon: Bot },
      { id: 'reports', module: 'reports', label: 'Reports', hint: 'PDF & printable output', href: '/dashboard/reports', icon: FileBarChart2 },
      { id: 'audit', module: 'audit', label: 'Audit trail', hint: 'Who changed what', href: '/dashboard/audit', icon: FileClock },
      { id: 'settings', module: 'settings', label: 'Settings', hint: 'Institution profile', href: '/dashboard/settings', icon: Settings2 },
      { id: 'themeStudio', module: 'themeStudio', label: 'Theme Studio', hint: 'Colours & type', href: '/dashboard/theme-studio', icon: Palette },
    ],
  },
];

const FOOTER: Array<Omit<NavRow, 'icon'> & { module: string; icon: LucideIcon }> = [
  { id: 'help', module: 'help', label: 'Help & support', href: '/dashboard/help', icon: LifeBuoy },
];

/** Counts that belong on an icon's corner, in the rail as pills. */
function countsFor(counts: ModuleCounts): Record<string, number> {
  const map: Record<string, number> = {};
  for (const [key, value] of Object.entries(counts)) {
    if (typeof value === 'number' && value > 0) map[key] = value;
  }
  return map;
}

export function buildSections(
  canAccess: (module: string) => boolean,
  counts: ModuleCounts,
): NavSection[] {
  const badges = countsFor(counts);
  const rows = (items: Group['items']): NavRow[] =>
    items
      .filter((item) => canAccess(item.module))
      .map<NavRow>((item) => {
        const { icon, ...rest } = item;
        const Icon = icon;
        return {
          ...rest,
          icon: <Icon className="h-[17px] w-[17px]" aria-hidden="true" />,
          badge: badges[item.id],
          dot: item.id === 'communications' && Boolean(counts.communications),
        };
      });

  const academic: NavRow[] = rows(GROUPS[1].items);
  const sections: NavSection[] = [
    { id: 'command', label: GROUPS[0].label, items: rows(GROUPS[0].items) },
    {
      id: 'academic-operations',
      label: GROUPS[1].label,
      // A group whose page is open stays legible from the shell.
      items: academic.length
        ? [
            {
              id: 'academic',
              label: 'Academic operations',
              icon: <GraduationCap className="h-[17px] w-[17px]" aria-hidden="true" />,
              children: academic,
            },
          ]
        : [],
    },
    { id: 'revenue', label: GROUPS[2].label, items: rows(GROUPS[2].items) },
    { id: 'logistics', label: GROUPS[3].label, items: rows(GROUPS[3].items) },
    { id: 'system', label: GROUPS[4].label, items: rows(GROUPS[4].items) },
  ];

  return sections.filter((section) => section.items.length > 0);
}

export function buildFooter(canAccess: (module: string) => boolean): NavRow[] {
  return FOOTER.filter((item) => canAccess(item.module)).map<NavRow>((item) => {
    const { icon, ...rest } = item;
    const Icon = icon;
    return { ...rest, icon: <Icon className="h-[17px] w-[17px]" aria-hidden="true" /> };
  });
}

/**
 * A school has one register, so there is no workspace switcher to invent: the
 * saved frame names the frame itself, which is what the picker shows.
 */
export function frameOptions(brandShortName: string) {
  return [
    { id: 'main', label: `Frame · ${brandShortName || 'This school'}` },
    { id: 'focus', label: 'Frame · Focus (no counts)' },
  ];
}
