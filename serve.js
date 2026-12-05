// Local preview server for site/. Usage: bun run serve.js
const root = import.meta.dir + "/site";
const port = Number(process.env.PORT || 4330);
Bun.serve({
  port,
  async fetch(req) {
    let path = decodeURIComponent(new URL(req.url).pathname);
    if (path.includes("..")) return new Response("Bad path", { status: 400 });
    if (path.endsWith("/")) path += "index.html";
    const file = Bun.file(root + path);
    return (await file.exists()) ? new Response(file) : new Response("Not found", { status: 404 });
  },
});
console.log(`headroom preview on http://localhost:${port}`);
