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

type Group = {
  label: string;
  labelSw: string;
  items: Array<Omit<NavRow, 'icon'> & { module: string; icon: LucideIcon; labelSw: string; hintSw?: string }>;
};

const GROUPS: Group[] = [
  {
    label: 'Command',
    labelSw: 'Amri',
    items: [
      { id: 'dashboard', module: 'dashboard', label: 'Command deck', labelSw: 'Dashibodi', hint: 'Live overview', hintSw: 'Mwongozo wa moja kwa moja', href: '/dashboard', icon: LayoutDashboard },
      { id: 'analytics', module: 'analytics', label: 'Analytics', labelSw: 'Takwimu', hint: 'Trends & forecasts', hintSw: 'Mwenendo na makadirio', href: '/dashboard/analytics', icon: ChartNoAxesCombined },
      { id: 'communications', module: 'communications', label: 'Communications', labelSw: 'Mawasiliano', hint: 'Guardian & staff email', hintSw: 'Barua za walezi na wafanyakazi', href: '/dashboard/communications', icon: Mails },
    ],
  },
  {
    label: 'Academic operations',
    labelSw: 'Shughuli za kitaaluma',
    items: [
      { id: 'students', module: 'students', label: 'Students', labelSw: 'Wanafunzi', hint: 'Enrolment & records', hintSw: 'Usajili na rekodi', href: '/dashboard/students', icon: Users },
      { id: 'attendance', module: 'attendance', label: 'Attendance', labelSw: 'Mahudhurio', hint: 'Presence register', hintSw: 'Sajili ya mahudhurio', href: '/dashboard/attendance', icon: ClipboardCheck },
      { id: 'academics', module: 'academics', label: 'Academics', labelSw: 'Taaluma', hint: 'Scores & grading', hintSw: 'Alama na upimaji', href: '/dashboard/academics', icon: GraduationCap },
      { id: 'timetable', module: 'timetable', label: 'Timetable', labelSw: 'Ratiba', hint: 'Period planner', hintSw: 'Mpango wa vipindi', href: '/dashboard/timetable', icon: CalendarDays },
    ],
  },
  {
    label: 'Revenue & resources',
    labelSw: 'Mapato na rasilimali',
    items: [
      { id: 'finance', module: 'finance', label: 'Finance', labelSw: 'Fedha', hint: 'Fees & reconciliation', hintSw: 'Ada na marekebisho', href: '/dashboard/finance', icon: Banknote },
      { id: 'canteen', module: 'canteen', label: 'Canteen', labelSw: 'Kantini', hint: 'Cards & baskets', hintSw: 'Kadi na vyakula', href: '/dashboard/canteen', icon: UtensilsCrossed },
      { id: 'assets', module: 'assets', label: 'Inventory', labelSw: 'Bidhaa', hint: 'Assets & stock', hintSw: 'Vifaa na stoo', href: '/dashboard/assets', icon: PackageSearch },
    ],
  },
  {
    label: 'Campus logistics',
    labelSw: 'Miundombinu ya kampasi',
    items: [
      { id: 'transport', module: 'transport', label: 'Transport', labelSw: 'Usafiri', hint: 'Routes & fleet', hintSw: 'Njia na magari', href: '/dashboard/transport', icon: Bus },
      { id: 'hostel', module: 'hostel', label: 'Hostel', labelSw: 'Bweni', hint: 'Wings & occupancy', hintSw: 'Mabweni na wakazi', href: '/dashboard/hostel', icon: BedDouble },
    ],
  },
  {
    label: 'Intelligence & system',
    labelSw: 'Akili na mfumo',
    items: [
      { id: 'ai-tools', module: 'ai-tools', label: 'Shule Guide', labelSw: 'Mwongozo wa Shule', hint: 'Ask, or speak', hintSw: 'Uliza, au ongea', href: '/dashboard/ai-tools', icon: Bot },
      { id: 'reports', module: 'reports', label: 'Reports', labelSw: 'Ripoti', hint: 'PDF & printable output', hintSw: 'PDF na nyaraka za kuchapisha', href: '/dashboard/reports', icon: FileBarChart2 },
      { id: 'audit', module: 'audit', label: 'Audit trail', labelSw: 'Njia ya ukaguzi', hint: 'Who changed what', hintSw: 'Nani alibadilisha nini', href: '/dashboard/audit', icon: FileClock },
      { id: 'settings', module: 'settings', label: 'Settings', labelSw: 'Mipangilio', hint: 'Institution profile', hintSw: 'Wasifu wa taasisi', href: '/dashboard/settings', icon: Settings2 },
      { id: 'themeStudio', module: 'themeStudio', label: 'Theme Studio', labelSw: 'Studio ya Mada', hint: 'Colours & type', hintSw: 'Rangi na herufi', href: '/dashboard/theme-studio', icon: Palette },
    ],
  },
];

const FOOTER: Array<Omit<NavRow, 'icon'> & { module: string; icon: LucideIcon; labelSw: string }> = [
  { id: 'help', module: 'help', label: 'Help & support', labelSw: 'Msaada na usaidizi', href: '/dashboard/help', icon: LifeBuoy },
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
  sw = false,
): NavSection[] {
  const badges = countsFor(counts);
  const rows = (items: Group['items']): NavRow[] =>
    items
      .filter((item) => canAccess(item.module))
      .map<NavRow>((item) => {
        const { icon, labelSw, hintSw, ...rest } = item;
        const Icon = icon;
        return {
          ...rest,
          label: sw ? labelSw : item.label,
          hint: hintSw !== undefined || item.hint !== undefined
            ? (sw ? hintSw ?? item.hint : item.hint)
            : undefined,
          icon: <Icon className="h-[17px] w-[17px]" aria-hidden="true" />,
          badge: badges[item.id],
          dot: item.id === 'communications' && Boolean(counts.communications),
        };
      });

  const academic: NavRow[] = rows(GROUPS[1].items);
  const sections: NavSection[] = [
    { id: 'command', label: sw ? GROUPS[0].labelSw : GROUPS[0].label, items: rows(GROUPS[0].items) },
    {
      id: 'academic-operations',
      label: sw ? GROUPS[1].labelSw : GROUPS[1].label,
      // A group whose page is open stays legible from the shell.
      items: academic.length
        ? [
            {
              id: 'academic',
              label: sw ? GROUPS[1].labelSw : GROUPS[1].label,
              icon: <GraduationCap className="h-[17px] w-[17px]" aria-hidden="true" />,
              children: academic,
            },
          ]
        : [],
    },
    { id: 'revenue', label: sw ? GROUPS[2].labelSw : GROUPS[2].label, items: rows(GROUPS[2].items) },
    { id: 'logistics', label: sw ? GROUPS[3].labelSw : GROUPS[3].label, items: rows(GROUPS[3].items) },
    { id: 'system', label: sw ? GROUPS[4].labelSw : GROUPS[4].label, items: rows(GROUPS[4].items) },
  ];

  return sections.filter((section) => section.items.length > 0);
}

export function buildFooter(canAccess: (module: string) => boolean, sw = false): NavRow[] {
  return FOOTER.filter((item) => canAccess(item.module)).map<NavRow>((item) => {
    const { icon, labelSw, ...rest } = item;
    const Icon = icon;
    return {
      ...rest,
      label: sw ? labelSw : item.label,
      icon: <Icon className="h-[17px] w-[17px]" aria-hidden="true" />,
    };
  });
}

/**
 * A school has one register, so there is no workspace switcher to invent: the
 * saved frame names the frame itself, which is what the picker shows.
 */
export function frameOptions(brandShortName: string, sw = false) {
  return [
    { id: 'main', label: sw ? `Kikao · ${brandShortName || 'Shule hii'}` : `Frame · ${brandShortName || 'This school'}` },
    { id: 'focus', label: sw ? 'Kikao · Mwelekeo (bila hesabu)' : 'Frame · Focus (no counts)' },
  ];
}
