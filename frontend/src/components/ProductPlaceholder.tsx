const PALETTES: ReadonlyArray<readonly [string, string]> = [
  ["#0f766e", "#14b8a6"],
  ["#3730a3", "#6366f1"],
  ["#9a3412", "#f59e0b"],
  ["#9d174d", "#ec4899"],
  ["#3f3f46", "#71717a"],
  ["#6b21a8", "#a855f7"],
  ["#065f46", "#10b981"],
];

function hashText(text: string): number {
  let hash = 0;
  for (let index = 0; index < text.length; index += 1) {
    hash = (hash * 31 + text.charCodeAt(index)) | 0;
  }
  return Math.abs(hash);
}

function initials(name: string): string {
  return name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((word) => word[0])
    .join("")
    .toUpperCase();
}

type ProductPlaceholderProps = {
  name: string;
  productCode: string;
  className?: string;
};

/** Placeholder determinista de imagen de producto: color por código + iniciales. */
export function ProductPlaceholder({
  name,
  productCode,
  className = "",
}: ProductPlaceholderProps) {
  const [from, to] = PALETTES[hashText(productCode) % PALETTES.length];

  return (
    <div
      aria-hidden="true"
      className={`flex items-center justify-center ${className}`}
      style={{ background: `linear-gradient(135deg, ${from}, ${to})` }}
    >
      <div className="text-center text-white/90">
        <span className="block text-4xl font-black tracking-tight sm:text-5xl">
          {initials(name)}
        </span>
        <span className="mt-1 block font-mono text-[11px] tracking-widest text-white/70">
          {productCode}
        </span>
      </div>
    </div>
  );
}
