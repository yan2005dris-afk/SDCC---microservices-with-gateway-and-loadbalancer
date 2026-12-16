import type { ResponseMeta } from "../types";

/** Muestra las cabeceras de trazabilidad del backend (nodo de BD, instancia, lag). */
export function MetaChips({ meta }: { meta: ResponseMeta }) {
  const items = [
    meta.databaseNode ? `BD: ${meta.databaseNode}` : null,
    meta.instanceId ? `Instancia: ${meta.instanceId}` : null,
    meta.replicationLagMs ? `Lag réplica: ${meta.replicationLagMs} ms` : null,
  ].filter((item): item is string => item !== null);

  if (items.length === 0) return null;

  return (
    <div className="flex flex-wrap gap-2">
      {items.map((item) => (
        <span
          key={item}
          className="rounded-md bg-gray-100 px-2 py-1 font-mono text-[11px] text-gray-600"
        >
          {item}
        </span>
      ))}
    </div>
  );
}
