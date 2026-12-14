import { NextResponse } from "next/server";
import { checkDb } from "@/lib/db";
export const dynamic = "force-dynamic";
export async function GET() {
  const db = await checkDb();
  return NextResponse.json({ status: "ok", app: "hello-factory", time: new Date().toISOString(), db });
}
