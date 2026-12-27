package sample.api;

/** The response body for a product. Must match the Product schema in openapi.json. */
public record Product(String id, String name, int priceCents) {}
