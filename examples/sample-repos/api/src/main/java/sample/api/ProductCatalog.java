package sample.api;

import java.util.Map;
import java.util.Optional;

/** In-memory product data. */
public final class ProductCatalog {
  private static final Map<String, Product> PRODUCTS =
      Map.of(
          "p1", new Product("p1", "Desk lamp", 2499),
          "p2", new Product("p2", "Notebook", 450));

  public Optional<Product> findById(String id) {
    return Optional.ofNullable(PRODUCTS.get(id));
  }
}
