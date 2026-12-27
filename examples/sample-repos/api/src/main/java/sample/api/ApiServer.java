package sample.api;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.util.Map;
import java.util.Optional;

/** Serves GET /products/{id}. */
public final class ApiServer {
  private static final String PRODUCTS_PATH = "/products/";
  private static final int DEFAULT_PORT = 8080;

  private final ObjectMapper json = new ObjectMapper();
  private final ProductCatalog catalog;
  private final HttpServer server;

  public ApiServer(ProductCatalog catalog, int port) throws IOException {
    this.catalog = catalog;
    this.server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), port), 0);
    server.createContext(PRODUCTS_PATH, this::handleProduct);
  }

  public static void main(String[] args) throws IOException {
    int port = Integer.parseInt(System.getenv().getOrDefault("PORT", String.valueOf(DEFAULT_PORT)));
    new ApiServer(new ProductCatalog(), port).start();
  }

  public void start() {
    server.start();
  }

  public void stop() {
    server.stop(0);
  }

  public int port() {
    return server.getAddress().getPort();
  }

  private void handleProduct(HttpExchange exchange) throws IOException {
    try (exchange) {
      if (!"GET".equals(exchange.getRequestMethod())) {
        sendError(exchange, 405, "METHOD_NOT_ALLOWED", "Only GET is supported");
        return;
      }
      String id = exchange.getRequestURI().getPath().substring(PRODUCTS_PATH.length());
      Optional<Product> product = catalog.findById(id);
      if (product.isPresent()) {
        send(exchange, 200, product.get());
      } else {
        sendError(exchange, 404, "PRODUCT_NOT_FOUND", "No product has this id");
      }
    }
  }

  private void sendError(HttpExchange exchange, int status, String code, String message)
      throws IOException {
    send(exchange, status, Map.of("error", Map.of("code", code, "message", message)));
  }

  private void send(HttpExchange exchange, int status, Object body) throws IOException {
    byte[] bytes = json.writeValueAsBytes(body);
    exchange.getResponseHeaders().set("Content-Type", "application/json");
    exchange.sendResponseHeaders(status, bytes.length);
    exchange.getResponseBody().write(bytes);
  }
}
