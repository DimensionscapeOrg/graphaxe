package gx.textures;

/** The file `Bc7Encoder.encodeImage` writes its blocks in. */
enum abstract Bc7Container(Int) from Int to Int
{
	/** DDS with a DX10 header, as the build pipeline's BC7 variant. */
	var DDS = 0;
	/** KTX2, blocks stored as they are. */
	var KTX2 = 1;
	/** KTX2 with ZLIB supercompression: smaller on disk, inflated on load (see `Ktx2Writer`). Native targets only. */
	var KTX2_ZLIB = 2;
}
