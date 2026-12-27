## TypeScript BFF rules

- Call the API using types generated from its contract. When the contract changes, update the local copy, then rerun the generator.
- Shape data for the UI here: combine, rename and format. Business rules belong in the API.
- Map API responses to BFF responses field by field. Never pass an upstream body straight through.
- Keep `strict` on. Do not use `any`. Check data from outside the process at runtime before trusting its type.
- Treat a newly added API field as possibly missing, because an older API may still be deployed. Do not fail the request over it.
- Every upstream call needs a timeout and a defined result for failure. Do not forward upstream error bodies.
- Test with a fake upstream: success, upstream error and timeout.
