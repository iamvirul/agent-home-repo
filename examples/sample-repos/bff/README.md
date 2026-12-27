# Sample BFF

A minimal TypeScript backend for frontend. It calls the API using types generated from `contracts/api.openapi.json`, a copy of the API's contract. `openapi.json` is the contract this repo owns.

After updating the copy, run `npm run generate`. Start it with `API_URL=http://localhost:8080 npm start`.
