package gx.textures;

/**
 * Residency-control mode used by {@link TextureStream}.
 *
 * `MANUAL` keeps already loaded entries resident until higher-level code explicitly evicts them or
 * calls `enforceBudget()`.
 *
 * `AUTOMATIC` enforces the configured resident-entry and resident-byte budgets whenever requests
 * change or new texture levels finish loading.
 */
enum TextureStreamMode
{
	/** Keep loaded entries resident until code explicitly evicts them or enforces the budget. */
	MANUAL;

	/** Enforce the configured residency budgets automatically after stream activity. */
	AUTOMATIC;
}
