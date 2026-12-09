import {
  createContext,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import type { Product } from "../types";

export type CartLine = {
  productCode: string;
  name: string;
  unitPrice: number;
  quantity: number;
  stock: number;
};

type CartContextValue = {
  lines: CartLine[];
  count: number;
  total: number;
  add: (product: Product, quantity?: number) => void;
  updateQuantity: (productCode: string, quantity: number) => void;
  remove: (productCode: string) => void;
  clear: () => void;
};

const STORAGE_KEY = "sdcc-cart-v1";

const CartContext = createContext<CartContextValue | null>(null);

function loadCart(): CartLine[] {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return [];
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter(
      (line): line is CartLine =>
        typeof line === "object" &&
        line !== null &&
        typeof (line as CartLine).productCode === "string" &&
        typeof (line as CartLine).quantity === "number" &&
        (line as CartLine).quantity > 0,
    );
  } catch {
    return [];
  }
}

/** Limita la cantidad al rango [1, stock]; devuelve 0 si no hay stock. */
function clampQuantity(quantity: number, stock: number): number {
  const max = Math.max(0, stock);
  if (max === 0) return 0;
  return Math.min(Math.max(1, Math.floor(quantity)), max);
}

export function CartProvider({ children }: { children: ReactNode }) {
  const [lines, setLines] = useState<CartLine[]>(loadCart);

  useEffect(() => {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(lines));
  }, [lines]);

  const value = useMemo<CartContextValue>(() => {
    const count = lines.reduce((total, line) => total + line.quantity, 0);
    const total = lines.reduce((sum, line) => sum + line.quantity * line.unitPrice, 0);

    return {
      lines,
      count,
      total,

      add: (product, quantity = 1) =>
        setLines((current) => {
          const amount = clampQuantity(quantity, product.stock);
          if (amount === 0) return current;

          const existing = current.find((line) => line.productCode === product.productCode);
          if (existing) {
            return current.map((line) =>
              line.productCode === product.productCode
                ? {
                    ...line,
                    name: product.name,
                    unitPrice: product.unitPrice,
                    stock: product.stock,
                    quantity: clampQuantity(line.quantity + amount, product.stock),
                  }
                : line,
            );
          }

          return [
            ...current,
            {
              productCode: product.productCode,
              name: product.name,
              unitPrice: product.unitPrice,
              quantity: amount,
              stock: product.stock,
            },
          ];
        }),

      updateQuantity: (productCode, quantity) =>
        setLines((current) =>
          quantity <= 0
            ? current.filter((line) => line.productCode !== productCode)
            : current.map((line) =>
                line.productCode === productCode
                  ? { ...line, quantity: clampQuantity(quantity, line.stock) }
                  : line,
              ),
        ),

      remove: (productCode) =>
        setLines((current) => current.filter((line) => line.productCode !== productCode)),

      clear: () => setLines([]),
    };
  }, [lines]);

  return <CartContext.Provider value={value}>{children}</CartContext.Provider>;
}

export function useCart(): CartContextValue {
  const context = useContext(CartContext);
  if (!context) throw new Error("useCart debe usarse dentro de <CartProvider>");
  return context;
}
