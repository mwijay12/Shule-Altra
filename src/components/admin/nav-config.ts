'use client';

/**
 * @fileOverview Navigation model for the aurora admin shell.
 */

import {
  LayoutDashboard,
  ChartNoAxesCombined,
  Users,
  ClipboardCheck,
  GraduationCap,
  Banknote,
  UtensilsCrossed,
  PackageSearch,
  CalendarDays,
  Bus,
  BedDouble,
  FileBarChart2,
  Settings2,
  Palette,
  LifeBuoy,
  Mails,
  FileClock,
  Bot,
  type LucideIcon,
} from 'lucide-react';

export interface NavItem {
  title: string;
  titleSw: string;
  url: string;
  icon: LucideIcon;
  module: string;
  hint?: string;
  hintSw?: string;
  badge?: string;
}

export interface NavGroup {
  label: string;
  labelSw: string;
  items: NavItem[];
}

export const NAV_GROUPS: NavGroup[] = [
  {
    label: 'Command', labelSw: 'Amri',
    items: [
      { title: 'Command deck', titleSw: 'Dashibodi', url: '/dashboard', icon: LayoutDashboard, module: 'dashboard', hint: 'Live overview', hintSw: 'Mwongozo wa moja kwa moja' },
      { title: 'Analytics', titleSw: 'Takwimu', url: '/dashboard/analytics', icon: ChartNoAxesCombined, module: 'analytics', hint: 'Trends & forecasts', hintSw: 'Mwenendo na makadirio' },
      { title: 'Communications', titleSw: 'Mawasiliano', url: '/dashboard/communications', icon: Mails, module: 'communications', hint: 'Guardian & staff email', hintSw: 'Barua za walezi na wafanyakazi' },
    ],
  },
  {
    label: 'Academic operations', labelSw: 'Shughuli za kitaaluma',
    items: [
      { title: 'Students', titleSw: 'Wanafunzi', url: '/dashboard/students', icon: Users, module: 'students', hint: 'Enrolment & records', hintSw: 'Usajili na rekodi' },
      { title: 'Attendance', titleSw: 'Mahudhurio', url: '/dashboard/attendance', icon: ClipboardCheck, module: 'attendance', hint: 'Presence register', hintSw: 'Sajili ya mahudhurio' },
      { title: 'Academics', titleSw: 'Taaluma', url: '/dashboard/academics', icon: GraduationCap, module: 'academics', hint: 'Scores & grading', hintSw: 'Alama na upimaji' },
      { title: 'Timetable', titleSw: 'Ratiba', url: '/dashboard/timetable', icon: CalendarDays, module: 'timetable', hint: 'Period planner', hintSw: 'Mpango wa vipindi' },
    ],
  },
  {
    label: 'Revenue & resources', labelSw: 'Mapato na rasilimali',
    items: [
      { title: 'Finance', titleSw: 'Fedha', url: '/dashboard/finance', icon: Banknote, module: 'finance', hint: 'Fees & reconciliation', hintSw: 'Ada na marekebisho' },
      { title: 'Canteen', titleSw: 'Kantini', url: '/dashboard/canteen', icon: UtensilsCrossed, module: 'canteen', hint: 'Cards & baskets', hintSw: 'Kadi na vyakula' },
      { title: 'Inventory', titleSw: 'Bidhaa', url: '/dashboard/assets', icon: PackageSearch, module: 'assets', hint: 'Assets & stock', hintSw: 'Vifaa na stoo' },
    ],
  },
  {
    label: 'Campus logistics', labelSw: 'Miundombinu ya kampasi',
    items: [
      { title: 'Transport', titleSw: 'Usafiri', url: '/dashboard/transport', icon: Bus, module: 'transport', hint: 'Routes & fleet', hintSw: 'Njia na magari' },
      { title: 'Hostel', titleSw: 'Bweni', url: '/dashboard/hostel', icon: BedDouble, module: 'hostel', hint: 'Wings & occupancy', hintSw: 'Mabweni na wakazi' },
    ],
  },
  {
    label: 'Intelligence & system', labelSw: 'Akili na mfumo',
    items: [
      { title: 'Shule Guide', titleSw: 'Mwongozo wa Shule', url: '/dashboard/ai-tools', icon: Bot, module: 'ai-tools', hint: 'Local system help', hintSw: 'Msaada wa mfumo wa ndani' },
      { title: 'Reports', titleSw: 'Ripoti', url: '/dashboard/reports', icon: FileBarChart2, module: 'reports', hint: 'PDF & printable output', hintSw: 'PDF na nyaraka za kuchapisha' },
      { title: 'Audit trail', titleSw: 'Njia ya ukaguzi', url: '/dashboard/audit', icon: FileClock, module: 'audit', hint: 'Who changed what, and when', hintSw: 'Nani alibadilisha nini, lini' },
      { title: 'Settings', titleSw: 'Mipangilio', url: '/dashboard/settings', icon: Settings2, module: 'settings', hint: 'Institution profile', hintSw: 'Wasifu wa taasisi' },
      { title: 'Theme Studio', titleSw: 'Studio ya Mada', url: '/dashboard/theme-studio', icon: Palette, module: 'themeStudio', hint: 'Colours, type & letterhead', hintSw: 'Rangi, herufi na karatasi ya barua' },
      { title: 'Help', titleSw: 'Msaada', url: '/dashboard/help', icon: LifeBuoy, module: 'help', hint: 'Support desk', hintSw: 'Kituo cha msaada' },
    ],
  },
];

export const ALL_NAV_ITEMS: NavItem[] = NAV_GROUPS.flatMap((group) => group.items);
