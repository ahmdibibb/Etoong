import type { EdgeResponse } from "./http.ts";

export type DbErrorLike = { code?: string; message?: string } | null | undefined;

const GENERIC: Record<string, { status: number; message: string }> = {
  "42501": { status: 403, message: "Akses ditolak" },
  "23514": { status: 400, message: "Permintaan tidak valid" },
  "P0002": { status: 404, message: "Data tidak ditemukan" },
  "23505": { status: 409, message: "Data sudah ada" },
};

/** Galat DB hanya diterjemahkan per kode; teks asli tidak pernah ke klien. */
export function mapDbError(error: DbErrorLike, fallback: string): EdgeResponse {
  const mapped = error?.code ? GENERIC[error.code] : undefined;
  if (mapped) return { status: mapped.status, body: { error: mapped.message } };
  return { status: 500, body: { error: fallback } };
}

export function isEmailExists(error: DbErrorLike): boolean {
  if (!error) return false;
  if (error.code === "email_exists") return true;
  return /already (been )?registered|email.*exists/i.test(error.message ?? "");
}
