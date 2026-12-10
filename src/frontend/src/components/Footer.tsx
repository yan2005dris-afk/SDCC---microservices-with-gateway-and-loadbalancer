import { Link } from "react-router-dom";

const SHOP_LINKS = [
  { to: "/", label: "Catálogo" },
  { to: "/pedidos", label: "Mis pedidos" },
  { to: "/carrito", label: "Carrito" },
];

const CURRENT_YEAR = new Date().getFullYear();

export function Footer() {
  return (
    <footer className="border-t border-gray-100 bg-gray-50">
      <div className="mx-auto max-w-7xl px-4 py-12 sm:px-6 lg:px-8">
        <div className="grid grid-cols-2 gap-8 sm:grid-cols-4">
          <div className="col-span-2 sm:col-span-2">
            <p className="text-sm font-semibold text-gray-900">SDCC Store</p>
            <p className="mt-2 max-w-sm text-sm text-gray-500">
              Tienda de demostración del sistema de pedidos distribuido:
              gateway, descubrimiento de servicios, Saga y mensajería.
            </p>
          </div>

          <nav aria-labelledby="footer-shop">
            <h2 id="footer-shop" className="text-sm font-medium text-gray-900">
              Tienda
            </h2>
            <ul className="mt-4 space-y-2 text-sm text-gray-500">
              {SHOP_LINKS.map((link) => (
                <li key={link.to}>
                  <Link to={link.to} className="hover:text-gray-900">
                    {link.label}
                  </Link>
                </li>
              ))}
            </ul>
          </nav>

          <nav aria-labelledby="footer-arch">
            <h2 id="footer-arch" className="text-sm font-medium text-gray-900">
              Arquitectura
            </h2>
            <ul className="mt-4 space-y-2 text-sm text-gray-500">
              <li>API Gateway · Eureka</li>
              <li>Order · Inventory</li>
              <li>Saga · Outbox · RabbitMQ</li>
            </ul>
          </nav>
        </div>

        <div className="mt-10 flex flex-col gap-4 border-t border-gray-200 pt-8 sm:flex-row sm:items-center sm:justify-between">
          <p className="text-xs text-gray-500">
            © {CURRENT_YEAR} SDCC · Aplicaciones Distribuidas
          </p>
          <p className="text-xs text-gray-500">
            Frontend React servido por nginx · /api → api-gateway:8080
          </p>
        </div>
      </div>
    </footer>
  );
}
