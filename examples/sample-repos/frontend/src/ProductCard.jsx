/** @param {{ product: import("./bffClient.js").ProductView }} props */
export function ProductCard({ product }) {
  return (
    <article aria-label={product.name}>
      <h1>{product.name}</h1>
      <p>{product.displayPrice}</p>
    </article>
  );
}
