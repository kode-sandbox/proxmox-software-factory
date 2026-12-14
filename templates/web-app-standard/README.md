# Golden Template: web-app-standard

## 使い方
```bash
cp -r templates/web-app-standard apps/{slug}
# compose.yaml と package.json の {slug} / hello 名を置換し、spec.md を埋める
```

## 制約
- Next.js App Router / `output: 'standalone'`、TypeScript、Tailwind CSS、shadcn/ui、Drizzle ORM、Vercel AI SDK (`ai`) + Zod
- `/healthz` はアプリ稼働状態とDB疎通状態をJSONで返すこと（Gate 3が依存）
- 外部副作用のある操作は HITL 承認ステップ必須（`spec.md` に承認境界を明記）

## Iter 2 worker拡張方針
`compose.yaml` の `# === Iter 2: worker ===` 位置に、同一イメージから起動する `worker` サービス（`pg-boss` 利用、エントリ `src/worker/index.ts`）を追加する。Web単一コンテナの現行構成は無改修で拡張できる。
