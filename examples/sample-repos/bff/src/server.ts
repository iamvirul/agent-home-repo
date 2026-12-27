import { createServer, type Server, type ServerResponse } from "node:http";
import { fetchProduct, UpstreamError } from "./apiClient.ts";
import { toProductView } from "./productView.ts";

const PRODUCT_ROUTE = /^\/bff\/products\/([^/?]+)$/;

function send(response: ServerResponse, status: number, body: unknown): void {
  response.writeHead(status, { "content-type": "application/json" }).end(JSON.stringify(body));
}

function sendError(response: ServerResponse, status: number, code: string, message: string): void {
  send(response, status, { error: { code, message } });
}

async function handleProduct(apiUrl: string, id: string, response: ServerResponse): Promise<void> {
  try {
    const product = await fetchProduct(apiUrl, id);
    if (product === null) sendError(response, 404, "PRODUCT_NOT_FOUND", "No product has this id");
    else send(response, 200, toProductView(product));
  } catch (error) {
    if (error instanceof UpstreamError) {
      console.error(JSON.stringify({ level: "error", message: error.message }));
      sendError(response, 502, "UPSTREAM_FAILED", "Product data is unavailable");
    } else {
      console.error(JSON.stringify({ level: "error", message: String(error) }));
      sendError(response, 500, "INTERNAL_ERROR", "Something went wrong");
    }
  }
}

export function createBff(apiUrl: string): Server {
  return createServer((request, response) => {
    const id = PRODUCT_ROUTE.exec(request.url ?? "")?.[1];
    if (request.method !== "GET" || id === undefined) {
      sendError(response, 404, "ROUTE_NOT_FOUND", "No such route");
      return;
    }
    let decoded: string;
    try {
      decoded = decodeURIComponent(id);
    } catch {
      sendError(response, 400, "INVALID_ID", "The product id is not valid");
      return;
    }
    void handleProduct(apiUrl, decoded, response);
  });
}
