package sample.api;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.File;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Set;
import java.util.TreeSet;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class ApiServerTest {
  private static final ObjectMapper JSON = new ObjectMapper();
  private ApiServer server;

  @BeforeEach
  void startServer() throws Exception {
    server = new ApiServer(new ProductCatalog(), 0);
    server.start();
  }

  @AfterEach
  void stopServer() {
    server.stop();
  }

  @Test
  void returnsProduct() throws Exception {
    HttpResponse<String> response = get("/products/p1");

    assertEquals(200, response.statusCode());
    JsonNode product = JSON.readTree(response.body());
    assertEquals("Desk lamp", product.get("name").asText());
    assertEquals(2499, product.get("priceCents").asInt());
  }

  @Test
  void returnsNotFoundForUnknownProduct() throws Exception {
    HttpResponse<String> response = get("/products/missing");

    assertEquals(404, response.statusCode());
    assertEquals(
        "PRODUCT_NOT_FOUND", JSON.readTree(response.body()).at("/error/code").asText());
  }

  @Test
  void responseFieldsMatchTheContract() throws Exception {
    JsonNode schema =
        JSON.readTree(new File("openapi.json")).at("/components/schemas/Product/properties");
    JsonNode product = JSON.readTree(get("/products/p1").body());

    assertEquals(fieldNames(schema), fieldNames(product));
  }

  private static Set<String> fieldNames(JsonNode node) {
    Set<String> names = new TreeSet<>();
    node.fieldNames().forEachRemaining(names::add);
    return names;
  }

  private HttpResponse<String> get(String path) throws Exception {
    try (HttpClient client = HttpClient.newHttpClient()) {
      URI uri = URI.create("http://localhost:" + server.port() + path);
      return client.send(
          HttpRequest.newBuilder(uri).build(), HttpResponse.BodyHandlers.ofString());
    }
  }
}
