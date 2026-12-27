/**
 * Matches ProductView in contracts/bff.openapi.json.
 * @typedef {object} ProductView
 * @property {string} id
 * @property {string} name
 * @property {string} displayPrice
 */

/**
 * Returns the product, or null when it does not exist.
 * @param {string} id
 * @param {AbortSignal} [signal]
 * @returns {Promise<ProductView | null>}
 */
export async function getProduct(id, signal) {
  const response = await fetch(`/bff/products/${encodeURIComponent(id)}`, { signal });
  if (response.status === 404) return null;
  if (!response.ok) throw new Error(`Product request failed with status ${response.status}`);
  return response.json();
}
