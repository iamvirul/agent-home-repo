import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, test, vi } from "vitest";
import contract from "../contracts/bff.openapi.json";
import { ProductPage } from "./ProductPage.jsx";

/** Builds a product from the examples in the BFF contract. */
function exampleProduct() {
  const { properties } = contract.components.schemas.ProductView;
  return Object.fromEntries(Object.entries(properties).map(([name, schema]) => [name, schema.examples[0]]));
}

function stubBff(status, body) {
  vi.stubGlobal("fetch", vi.fn(async () => new Response(JSON.stringify(body), { status })));
}

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

test("shows the product name and price", async () => {
  stubBff(200, exampleProduct());
  render(<ProductPage productId="p1" />);

  expect(screen.getByRole("status").textContent).toBe("Loading product…");
  expect(await screen.findByRole("heading", { name: "Desk lamp" })).toBeTruthy();
  expect(screen.getByText("$24.99")).toBeTruthy();
});

test("says when the product does not exist", async () => {
  stubBff(404, {});
  render(<ProductPage productId="none" />);
  expect(await screen.findByText("Product not found.")).toBeTruthy();
});

test("shows an error when the request fails", async () => {
  stubBff(502, {});
  render(<ProductPage productId="p1" />);
  expect((await screen.findByRole("alert")).textContent).toContain("Could not load the product");
});
