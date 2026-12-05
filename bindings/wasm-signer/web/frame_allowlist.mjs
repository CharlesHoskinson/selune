// Default fail-closed frame ancestor allowlist.
// In production and local header-capable server deployments, signer_server.mjs serves the
// exact allowlisted parent origins synchronized with the HTTP CSP `frame-ancestors` header.
export const SERVED_ALLOWED_FRAME_ANCESTORS = Object.freeze([]);
