import { createBff } from "./server.ts";

const apiUrl = process.env["API_URL"];
if (!apiUrl) throw new Error("API_URL must be set, for example http://localhost:8080");

const port = Number(process.env["PORT"] ?? 3000);
createBff(apiUrl).listen(port, () => console.log(JSON.stringify({ level: "info", message: "BFF started", port })));
