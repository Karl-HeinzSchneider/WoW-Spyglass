import { randomUUID } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "csv-parse/sync";
import { CACHE_DIR } from "./config.js";

/** One DB2 table as rows keyed by column name (all values are strings). */
export type Table = Record<string, string>[];

/** A temporary server outage, reported by the CLI without a stack trace. */
export class WagoUnavailableError extends Error {
  constructor(status: number) {
    super(
      `wago.tools is temporarily unavailable (HTTP ${status}), possibly due to maintenance. ` +
        "Required game data could not be downloaded; please try again later.",
    );
    this.name = "WagoUnavailableError";
  }
}

/**
 * Downloads a DB2 table as CSV from wago.tools for the given build and locale, cached under
 * .cache/<build>/ so repeated runs are offline. Delete the cache to refresh. Pass `fields` when
 * a caller needs only a few columns from a wide table such as ItemSparse.
 */
export async function fetchTable(
  table: string,
  build: string,
  locale: string,
  fields?: readonly string[],
): Promise<Table> {
  const dir = resolve(CACHE_DIR, build);
  const file = resolve(dir, `${table}.${locale}.csv`);
  if (!existsSync(file)) {
    const url = `https://wago.tools/db2/${table}/csv?build=${build}&locale=${locale}`;
    process.stderr.write(`downloading ${table} (${locale}) ...\n`);
    const res = await fetch(url);
    if (res.status >= 500 && res.status <= 599) throw new WagoUnavailableError(res.status);
    if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
    const text = await res.text();
    if (!text.startsWith("ID,") && !text.includes(",ID,")) {
      throw new Error(`${url}: response is not a CSV table (build or table name wrong?)`);
    }
    mkdirSync(dir, { recursive: true });
    // Another worktree can read this cache while a download is being saved.
    const temp = `${file}.${randomUUID()}.tmp`;
    try {
      writeFileSync(temp, text, "utf-8");
      renameSync(temp, file);
    } finally {
      rmSync(temp, { force: true });
    }
  }
  const columns = fields ? (headers: string[]) => headers.map((name) => (fields.includes(name) ? name : false)) : true;
  return parse(readFileSync(file, "utf-8"), { columns, skip_empty_lines: true }) as Table;
}

export function int(value: string | undefined, fallback = 0): number {
  const n = Number.parseInt(value ?? "", 10);
  return Number.isFinite(n) ? n : fallback;
}
