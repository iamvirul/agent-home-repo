import type { components } from "./generated/api.ts";

export type Product = components["schemas"]["Product"];

export class UpstreamError extends Error {}

const TIMEOUT_MS = 2000;

function isProduct(value: unknown): value is Product {
  if (typeof value !== "object" || value === null) return false;
  const product = value as Record<string, unknown>;
  return (
    typeof product["id"] === "string" &&
    typeof product["name"] === "string" &&
    Number.isInteger(product["priceCents"])
  );
}

/** Returns the product, or null when the API does not have it. */
export async function fetchProduct(apiUrl: string, id: string, timeoutMs = TIMEOUT_MS): Promise<Product | null> {
  let response: Response;
  let body: unknown;
  try {
    response = await fetch(`${apiUrl}/products/${encodeURIComponent(id)}`, {
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (response.status === 404) return null;
    body = await response.json();
  } catch (error) {
    throw new UpstreamError("API request failed", { cause: error });
  }
  if (!response.ok) throw new UpstreamError(`API returned status ${response.status}`);
  if (!isProduct(body)) throw new UpstreamError("API returned an unexpected body");
  return body;
}
