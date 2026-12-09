import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { resolve, extname, sep } from "node:path";

const root = resolve(
  fileURLToPath(new URL("../", import.meta.url)),
  process.argv[2] || ".",
);
const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".webp": "image/webp",
  ".avif": "image/avif",
  ".woff2": "font/woff2",
  ".txt": "text/plain; charset=utf-8",
};
// Loopback-only preview. Production hosting should serve dist with compression and revalidation.
const server = createServer(async (req, res) => {
  try {
    if (!["GET", "HEAD"].includes(req.method)) {
      res.writeHead(405);
      res.end();
      return;
    }
    const pathname = decodeURIComponent(
      new URL(req.url, "http://localhost").pathname,
    );
    let file = resolve(root, `.${pathname}`);
    if (file !== root && !file.startsWith(root + sep)) {
      res.writeHead(403);
      res.end();
      return;
    }
    if ((await stat(file)).isDirectory()) file = resolve(file, "index.html");
    const extension = extname(file);
    if (!types[extension]) {
      res.writeHead(404);
      res.end();
      return;
    }
    const headers = {
      "Content-Type": types[extension],
      "Cache-Control": "no-cache",
      "X-Content-Type-Options": "nosniff",
      "Referrer-Policy": "strict-origin-when-cross-origin",
    };
    let data;
    const accept = req.headers["accept-encoding"] || "";
    for (const [encoding, suffix] of [
      ["br", ".br"],
      ["gzip", ".gz"],
    ]) {
      if (!accept.includes(encoding)) continue;
      try {
        data = await readFile(file + suffix);
        headers["Content-Encoding"] = encoding;
        headers.Vary = "Accept-Encoding";
        break;
      } catch {
        /* Source preview has no precompressed artifacts. */
      }
    }
    data ??= await readFile(file);
    headers["Content-Length"] = data.length;
    res.writeHead(200, headers);
    res.end(req.method === "HEAD" ? undefined : data);
  } catch (error) {
    res.writeHead(error instanceof URIError ? 400 : 404, {
      "Content-Type": "text/plain",
    });
    res.end("Not found");
  }
});
server.listen(4173, "127.0.0.1", () =>
  console.log("Summon preview: http://127.0.0.1:4173"),
);
server.on("error", (error) => {
  console.error(error.message);
  process.exitCode = 1;
});
