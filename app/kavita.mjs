// As much of a Kavita as the home's library asks of one: a library with one
// series, whose one chapter is three pictures; and what it was asked.

import { createServer } from "node:http";
import { crc32, deflateSync } from "node:zlib";

const series = { id: 3, name: "樣書", libraryId: 1, pages: 3, format: 1 };
const files = [{ id: 1, filePath: "/media/Scans/sample.cbz", bytes: 100, format: 1, extension: ".cbz" }];
const chapter = { id: 7, title: "第一章", range: "", number: "1", volumeId: 5, pages: 3, files };

/// A picture of one colour, as a PNG.
function picture(width, height, rgb) {
  const part = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const out = Buffer.alloc(8 + body.length);
    out.writeUInt32BE(data.length, 0);
    body.copy(out, 4);
    out.writeUInt32BE(crc32(body), 4 + body.length);
    return out;
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(width, 0);
  head.writeUInt32BE(height, 4);
  head.set([8, 2, 0, 0, 0], 8);
  const row = Buffer.concat([Buffer.from([0]), ...Array(width).fill(Buffer.from(rgb))]);
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    part("IHDR", head),
    part("IDAT", deflateSync(Buffer.concat(Array(height).fill(row)))),
    part("IEND", Buffer.alloc(0)),
  ]);
}
const pages = [[176, 58, 46], [40, 116, 166], [30, 132, 73]].map((rgb) => picture(300, 420, rgb));

/// Starts one for the holder of `key`. `images` are the pages it was asked
/// for, `progress` what it was told of where the person is.
export async function kavita(key) {
  const asked = { images: [], progress: [], port: 0 };
  let at = 0;
  const server = createServer(async (req, res) => {
    const url = new URL(req.url, "http://kavita");
    let body = "";
    for await (const part of req) body += part;
    const json = (value) => {
      res.writeHead(200, { "content-type": "application/json" });
      res.end(JSON.stringify(value));
    };
    const what = url.pathname.replace("/api/", "");
    if (what === "Plugin/authenticate" && url.searchParams.get("apiKey") === key) return json({ token: "the-token" });
    if (req.headers.authorization !== "Bearer the-token" && url.searchParams.get("apiKey") !== key) {
      return res.writeHead(401).end();
    }
    switch (what) {
      case "Server/server-info-slim": return json({ kavitaVersion: "0.9.1.4", installId: "x" });
      // Whose key it is: a user the home made themself, whom the library leaves as they are.
      case "Account": return json({ username: "ana", email: "ana@example.com" });
      case "Library/libraries": return json([{ id: 1, name: "Scans", type: 2 }]);
      case "Series/all-v2": return json([series]);
      case "Series/3": return json(series);
      case "Series/volumes": return json([{ id: 5, name: "1", minNumber: 1, chapters: [chapter] }]);
      case "Series/volume": return json({ id: 5, seriesId: 3, name: "1" });
      case "Series/chapter":
      case "Reader/continue-point": return json(chapter);
      case "Reader/get-progress": return json({ chapterId: 7, pageNum: at });
      case "Reader/progress":
        at = JSON.parse(body).pageNum;
        asked.progress.push(at);
        return res.writeHead(200).end();
      case "want-to-read": return json(false);
      case "want-to-read/v2":
      case "Collection":
      case "ReadingList/lists": return json([]);
      case "Reader/image": {
        const page = Number(url.searchParams.get("page"));
        asked.images.push(page);
        res.writeHead(200, { "content-type": "image/png" });
        return res.end(pages[page]);
      }
    }
    res.writeHead(404).end();
  });
  await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
  server.unref();
  asked.port = server.address().port;
  return asked;
}
