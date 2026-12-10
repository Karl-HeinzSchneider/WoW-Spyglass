import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "csv-parse/sync";
import { CACHE_DIR, primaryCheckout } from "./config.js";

const primaryCacheDir = resolve(primaryCheckout(), ".cache");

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
 * .cache/<build>/ so repeated runs are offline. Linked worktrees can also read the primary
 * checkout’s cache. Pass `fields` to select columns from wide tables such as ItemSparse.
 */
export async function fetchTable(
  table: string,
  build: string,
  locale: string,
  fields?: readonly string[],
): Promise<Table> {
  const dir = resolve(CACHE_DIR, build);
  const name = `${table}.${locale}.csv`;
  const localFile = resolve(dir, name);
  const primaryFile = resolve(primaryCacheDir, build, name);
  const file = existsSync(localFile) ? localFile : primaryFile;
  let text: string;
  if (existsSync(file)) {
    text = readFileSync(file, "utf-8");
  } else {
    const url = `https://wago.tools/db2/${table}/csv?build=${build}&locale=${locale}`;
    process.stderr.write(`downloading ${table} (${locale}) ...\n`);
    const res = await fetch(url);
    if (res.status >= 500 && res.status <= 599) throw new WagoUnavailableError(res.status);
    if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
    text = await res.text();
    if (!text.startsWith("ID,") && !text.includes(",ID,")) {
      throw new Error(`${url}: response is not a CSV table (build or table name wrong?)`);
    }
    mkdirSync(dir, { recursive: true });
    writeFileSync(localFile, text, "utf-8");
  }
  const columns = fields ? (headers: string[]) => headers.map((name) => (fields.includes(name) ? name : false)) : true;
  return parse(text, { columns, skip_empty_lines: true }) as Table;
}

export function int(value: string | undefined, fallback = 0): number {
  const n = Number.parseInt(value ?? "", 10);
  return Number.isFinite(n) ? n : fallback;
}
