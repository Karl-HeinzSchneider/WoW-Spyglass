import { existsSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { spawnSync } from "node:child_process";
import { requireAddons } from "./addons.js";
import { ROOT } from "./config.js";

// Linked worktrees share the client export next to the original checkout.
const commonDir = spawnSync("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"], {
  cwd: ROOT,
  encoding: "utf-8",
});
const checkout = commonDir.status === 0 ? dirname(commonDir.stdout.trim()) : ROOT;
const schema = resolve(checkout, "../_data/wow_forever/Interface/AddOns/Blizzard_SharedXML/UI.xsd");
if (!existsSync(schema)) {
  console.log(`XML validation skipped: Forever interface export schema not found at ${schema}`);
  process.exit(0);
}

const script = [
  "from pathlib import Path",
  "from lxml import etree",
  "import sys",
  "schema = etree.XMLSchema(etree.parse(sys.argv[1]))",
  "files = [p for root in sys.argv[2:] for p in Path(root).rglob('*.xml')]",
  "failed = []",
  "for path in files:",
  "    doc = etree.parse(str(path))",
  "    if not schema.validate(doc): failed.append(f'{path}: {schema.error_log.last_error}')",
  "print(f'XML schema OK ({len(files)} files) with {sys.argv[1]}' if not failed else '\\n'.join(failed))",
  "raise SystemExit(1 if failed else 0)",
].join("\n");

const result = spawnSync("python", ["-c", script, schema, ...requireAddons().map((addon) => addon.path)], {
  encoding: "utf-8",
});
if (result.error) {
  if ((result.error as NodeJS.ErrnoException).code === "ENOENT")
    throw new Error("python was not found; it is required for XML validation");
  throw result.error;
}
process.stdout.write(result.stdout);
process.stderr.write(result.stderr);
process.exit(result.status ?? 1);
