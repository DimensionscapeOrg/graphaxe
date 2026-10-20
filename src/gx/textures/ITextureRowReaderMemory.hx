package gx.textures;

/** Optional decoder-memory reporting; no retained full-image buffers. Reservations may include
 * native codec state and pending asynchronous opens. Not an allocator/process measurement.
 */
interface ITextureRowReaderMemory extends ITextureRowReader {
	var decoderReservedBytes(get, never):Int;
}
