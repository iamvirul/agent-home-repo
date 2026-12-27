import type { Product } from "./apiClient.ts";

/** The response body for a product. Must match ProductView in openapi.json. */
export interface ProductView {
  id: string;
  name: string;
  displayPrice: string;
}

const priceFormat = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" });

export function toProductView(product: Product): ProductView {
  return {
    id: product.id,
    name: product.name,
    displayPrice: priceFormat.format(product.priceCents / 100),
  };
}
