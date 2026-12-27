import { useEffect, useState } from "react";
import { getProduct } from "./bffClient.js";
import { ProductCard } from "./ProductCard.jsx";

/** @param {{ productId: string }} props */
export function ProductPage({ productId }) {
  const [state, setState] = useState({ status: "loading", product: null });

  useEffect(() => {
    const controller = new AbortController();
    getProduct(productId, controller.signal)
      .then((product) => setState({ status: product ? "ready" : "missing", product }))
      .catch(() => {
        if (!controller.signal.aborted) setState({ status: "failed", product: null });
      });
    return () => controller.abort();
  }, [productId]);

  if (state.status === "loading") return <p role="status">Loading product…</p>;
  if (state.status === "missing") return <p role="status">Product not found.</p>;
  if (state.status === "failed") return <p role="alert">Could not load the product. Try again later.</p>;
  return <ProductCard product={state.product} />;
}
