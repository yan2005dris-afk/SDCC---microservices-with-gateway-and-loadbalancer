const TONE_CLASSES = {
  green: "bg-emerald-50 text-emerald-700 ring-emerald-600/20",
  amber: "bg-amber-50 text-amber-700 ring-amber-600/20",
  red: "bg-rose-50 text-rose-700 ring-rose-600/20",
  purple: "bg-violet-50 text-violet-700 ring-violet-600/20",
  blue: "bg-sky-50 text-sky-700 ring-sky-600/20",
  gray: "bg-gray-100 text-gray-600 ring-gray-500/20",
} as const;

type Tone = keyof typeof TONE_CLASSES;

function toneFor(status: string): Tone {
  const value = status.toUpperCase();
  if (/(COMPLETED|CONFIRMED|PAID|AUTHORIZED|READY|SUCCESS)/.test(value)) return "green";
  if (/COMPENSAT/.test(value)) return "purple";
  if (/(FAIL|CANCEL|REJECT|ERROR)/.test(value)) return "red";
  if (/(PENDING|PROCESSING|STARTED|RESERVED|CREATED)/.test(value)) return "amber";
  if (/(IN_PROGRESS|RUNNING)/.test(value)) return "blue";
  return "gray";
}

/** Badge de estado de pedido o de saga con color según el estado. */
export function OrderStatusBadge({ status }: { status: string }) {
  const tone = toneFor(status);
  return (
    <span
      className={`inline-flex items-center rounded-full px-2.5 py-1 text-xs font-medium ring-1 ring-inset ${TONE_CLASSES[tone]}`}
    >
      {status}
    </span>
  );
}
