// LLM helpers are centralised here (Iter 3: point baseURL at the AI Gateway).
import { generateObject } from "ai";
import { z } from "zod";
export const scoreSchema = z.object({ score: z.number().min(0).max(100), reason: z.string() });
export { generateObject };
