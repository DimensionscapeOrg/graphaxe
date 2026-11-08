package gx.textures;

/** How hard `Bc7Encoder` looks for each block's encoding. */
enum abstract Bc7Quality(Int) from Int to Int
{
	/** Mode 6 only: one line through each block's colours and alphas. About twice as fast. */
	var FAST = 0;
	/** Also tries two-subset mode 1 on opaque blocks that one line fits poorly: sharper edges between colours. */
	var BALANCED = 1;
}
