import React from 'react'

import '@/i18n/i18n'

export function FilledBellIcon(props: React.ComponentProps<'svg'>): React.JSX.Element {
  return (
    <svg viewBox="0 0 24 24" aria-hidden {...props}>
      <path
        fill="currentColor"
        fillRule="evenodd"
        clipRule="evenodd"
        d="M5.25 9A6.75 6.75 0 0 1 12 2.25 6.75 6.75 0 0 1 18.75 9v3.75c0 .526.214 1.03.594 1.407l.53.532a.75.75 0 0 1-.53 1.28H4.656a.75.75 0 0 1-.53-1.28l.53-.532A1.989 1.989 0 0 0 5.25 12.75V9Zm6.75 12a3 3 0 0 0 2.996-2.825.75.75 0 0 0-.748-.8h-4.5a.75.75 0 0 0-.748.8A3 3 0 0 0 12 21Z"
      />
    </svg>
  )
}

export function DetachedHeadIcon({ className }: { className?: string }): React.JSX.Element {
  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={2}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      className={className}
    >
      <g transform="rotate(-16 12 9.2)">
        <ellipse cx={12} cy={9.2} rx={5.2} ry={6.3} />
        <path d="M7 8.6c1.6.6 3.3.9 5 .9s3.4-.3 5-.9" />
        <path d="M12.4 3c.8 1.9 1 4.1 1 6.2s-.2 4.3-1 6.2" />
      </g>
      <circle cx={12} cy={20} r={1.7} fill="currentColor" />
      <path d="M5.5 20h4.8" />
      <path d="M13.7 20h4.8" />
    </svg>
  )
}
