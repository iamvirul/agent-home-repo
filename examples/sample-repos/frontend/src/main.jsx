import { createRoot } from "react-dom/client";
import { ProductPage } from "./ProductPage.jsx";

const productId = new URLSearchParams(window.location.search).get("product") ?? "p1";
createRoot(document.getElementById("root")).render(<ProductPage key={productId} productId={productId} />);
