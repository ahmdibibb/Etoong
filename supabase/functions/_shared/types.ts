import type { DbErrorLike } from "./errors.ts";

export type RpcResult = { data: unknown; error: DbErrorLike };

export type CreateUserResult = {
  data: { user: { id: string } | null } | null;
  error: DbErrorLike;
};

export type AuthMutationResult = { error: DbErrorLike };

export type CreateUserInput = {
  email: string;
  password: string;
  email_confirm: boolean;
  user_metadata: Record<string, unknown>;
};

/** Permukaan admin Supabase yang dipakai handler; diuji dengan objek palsu. */
export interface AdminClient {
  rpc(name: string, params: Record<string, unknown>): Promise<RpcResult>;
  createUser(input: CreateUserInput): Promise<CreateUserResult>;
  deleteUser(id: string): Promise<AuthMutationResult>;
  updateUserById(id: string, attrs: Record<string, unknown>): Promise<AuthMutationResult>;
  generateLink(email: string): Promise<GenerateLinkResult>;
}

export type GenerateLinkResult = {
  data: { properties: { hashed_token: string } | null } | null;
  error: AuthErrorLike;
};

type AuthErrorLike = { status?: number; code?: string; message?: string } | null;

export type AuthSession = {
  access_token: string;
  refresh_token: string;
  expires_at?: number;
};

export type VerifyOtpResult = {
  data: { session: AuthSession | null } | null;
  error: AuthErrorLike;
};

/** Klien anon internal untuk menukar token_hash menjadi sesi di server. */
export interface AnonClient {
  verifyOtp(tokenHash: string): Promise<VerifyOtpResult>;
}

export type HandlerDeps = {
  admin: AdminClient;
};

export type HashingDeps = HandlerDeps & {
  hashPin: (pin: string) => Promise<string>;
};

export type HandlerInput = {
  actorId: string;
  body: Record<string, unknown>;
};

export function record(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" ? value as Record<string, unknown> : {};
}
