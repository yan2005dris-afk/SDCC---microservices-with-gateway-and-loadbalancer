type QuantityStepperProps = {
  value: number;
  max: number;
  onChange: (value: number) => void;
  label?: string;
};

export function QuantityStepper({ value, max, onChange, label = "Cantidad" }: QuantityStepperProps) {
  const limit = Math.max(1, max);

  return (
    <div className="inline-flex items-center rounded-md border border-gray-300 bg-white">
      <button
        type="button"
        aria-label={`Quitar una unidad de ${label}`}
        disabled={value <= 1}
        onClick={() => onChange(value - 1)}
        className="px-3 py-2 text-gray-600 transition hover:bg-gray-50 disabled:cursor-not-allowed disabled:opacity-40"
      >
        −
      </button>
      <input
        aria-label={label}
        type="number"
        min={1}
        max={limit}
        value={value}
        onChange={(event) => {
          const next = Number(event.target.value);
          if (Number.isFinite(next)) onChange(Math.min(Math.max(1, next), limit));
        }}
        className="w-12 border-0 bg-transparent p-0 text-center text-sm text-gray-900 focus:ring-0 [appearance:textfield] [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-outer-spin-button]:appearance-none"
      />
      <button
        type="button"
        aria-label={`Agregar una unidad de ${label}`}
        disabled={value >= limit}
        onClick={() => onChange(value + 1)}
        className="px-3 py-2 text-gray-600 transition hover:bg-gray-50 disabled:cursor-not-allowed disabled:opacity-40"
      >
        +
      </button>
    </div>
  );
}
