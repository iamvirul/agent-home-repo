## Java API rules

- This repo owns its API contract. Change the contract file first, then the code, then the tests.
- Keep HTTP handlers thin: parse, validate, call domain code, map the result. Domain code must not import HTTP or persistence classes.
- Use records for request and response bodies. Do not expose persistence entities.
- Add response fields freely. Never remove, rename or change the type of an existing one without approval.
- Return errors in the repo's existing error format, without stack traces or internal details.
- Use parameterized queries only. Put schema changes in a new migration, and never edit one that has been merged.
- Test each endpoint for success, invalid input and not found.
