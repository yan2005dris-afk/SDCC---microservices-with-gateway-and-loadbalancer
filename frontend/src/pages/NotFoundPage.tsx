import { Link } from "react-router-dom";

export function NotFoundPage() {
  return (
    <div className="py-16 text-center">
      <p className="text-sm font-semibold text-emerald-700">404</p>
      <h1 className="mt-2 text-2xl font-semibold text-gray-900">Página no encontrada</h1>
      <p className="mt-2 text-sm text-gray-600">
        La ruta que buscas no existe en la tienda.
      </p>
      <Link
        to="/"
        className="mt-6 inline-block rounded-md bg-emerald-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-emerald-800"
      >
        Volver al catálogo
      </Link>
    </div>
  );
}
