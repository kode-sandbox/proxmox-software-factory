import { Button } from "@/components/ui/button";
export const dynamic = "force-dynamic";
async function getHealth() {
  const base = process.env.INTERNAL_BASE_URL ?? "http://127.0.0.1:3000";
  try {
    const res = await fetch(`${base}/healthz`, { cache: "no-store" });
    return await res.json();
  } catch { return { status: "unknown", db: "unreachable" }; }
}
export default async function Page() {
  const health = await getHealth();
  return (
    <main className="mx-auto max-w-2xl p-8 space-y-4">
      <h1 className="text-3xl font-bold">Hello Factory</h1>
      <p className="text-slate-600">Software Factory dashboard</p>
      <div className="rounded border p-4 space-y-1">
        <p>App: hello-factory</p>
        <p>Time: {new Date().toISOString()}</p>
        <p>Status: {String(health.status ?? "unknown")}</p>
        <p>DB: {String(health.db ?? "unknown")}</p>
      </div>
      <Button>Factory Online</Button>
    </main>
  );
}
