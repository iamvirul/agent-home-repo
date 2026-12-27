import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer, type RequestListener, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { after, test } from "node:test";
import { fetchProduct, UpstreamError } from "../src/apiClient.ts";
import { createBff } from "../src/server.ts";

const PRODUCT = { id: "p1", name: "Desk lamp", priceCents: 2499 };
const servers: Server[] = [];

async function listen(server: Server): Promise<string> {
  servers.push(server);
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  return `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
}

/** Starts a fake API and a BFF that points at it. */
async function startBff(api: RequestListener): Promise<string> {
  return listen(createBff(await listen(createServer(api))));
}

after(() => servers.forEach((server) => { server.closeAllConnections(); server.close(); }));

test("returns a product shaped for display", async () => {
  const bff = await startBff((_, response) => response.end(JSON.stringify(PRODUCT)));

  const response = await fetch(`${bff}/bff/products/p1`);

  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { id: "p1", name: "Desk lamp", displayPrice: "$24.99" });
});

test("response fields match the contract", async () => {
  const bff = await startBff((_, response) => response.end(JSON.stringify(PRODUCT)));
  const contract = JSON.parse(await readFile("openapi.json", "utf8"));

  const body = (await (await fetch(`${bff}/bff/products/p1`)).json()) as object;

  assert.deepEqual(Object.keys(body).sort(), Object.keys(contract.components.schemas.ProductView.properties).sort());
});

test("passes on not found", async () => {
  const bff = await startBff((_, response) => response.writeHead(404).end("{}"));
  assert.equal((await fetch(`${bff}/bff/products/none`)).status, 404);
});

test("hides upstream error details", async () => {
  const bff = await startBff((_, response) => response.writeHead(500).end('{"secret":"stack trace"}'));

  const response = await fetch(`${bff}/bff/products/p1`);

  assert.equal(response.status, 502);
  assert.doesNotMatch(await response.text(), /stack trace/);
});

test("rejects an upstream body that breaks the contract", async () => {
  const bff = await startBff((_, response) => response.end('{"id":"p1"}'));
  assert.equal((await fetch(`${bff}/bff/products/p1`)).status, 502);
});

test("times out when the API does not answer", async () => {
  const api = await listen(createServer(() => {}));
  await assert.rejects(fetchProduct(api, "p1", 50), UpstreamError);
});
