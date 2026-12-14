import { drizzle } from "drizzle-orm/node-postgres";
import { Pool } from "pg";
const url = process.env.DATABASE_URL;
let pool: Pool | null = null;
export function getDb() {
  if (!url) return null;
  if (!pool) pool = new Pool({ connectionString: url, connectionTimeoutMillis: 2000 });
  return drizzle(pool);
}
export async function checkDb(): Promise<string> {
  if (!url) return "not_configured";
  try {
    const p = new Pool({ connectionString: url, connectionTimeoutMillis: 2000 });
    await p.query("select 1");
    await p.end();
    return "ok";
  } catch { return "error"; }
}
