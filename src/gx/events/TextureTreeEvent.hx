package gx.events;

import gx.textures.TextureResourceChangeType;
import gx.textures.TextureTree;
import gx.textures.TextureTreeEntry;
import gx.textures.TextureTreePage;

/**
 * Change event dispatched by {@link TextureTree}.
 *
 * Trees broadcast these events through `TextureTreeEvent.CHANGE` whenever pages or entries are added,
 * removed, updated, or when the entire tree is cleared.
 */
class TextureTreeEvent extends Event
{
	/** Canonical change event type for texture-tree mutations. */
	public static inline var CHANGE:EventType<TextureTreeEvent> = cast Event.CHANGE;

	/** Tree that emitted the change. */
	public var tree(default, null):TextureTree;
	/** Snapshot of the tree content revision at dispatch time. */
	public var contentRevision(default, null):Int;
	/** Entry associated with the change, when applicable. */
	public var entry(default, null):TextureTreeEntry;
	/** Stable id of the affected entry, when applicable. */
	public var entryId(default, null):String;
	/** Semantic change type. */
	public var changeType(default, null):TextureResourceChangeType;
	/** Snapshot of the tree layout revision at dispatch time. */
	public var layoutRevision(default, null):Int;
	/** Page associated with the change, when applicable. */
	public var page(default, null):TextureTreePage;
	/** Stable id of the affected page, when applicable. */
	public var pageId(default, null):String;

	/**
	 * Creates a change event.
	 *
	 * Higher-level code normally receives events from {@link TextureTree} rather than
	 * constructing them directly.
	 */
	public function new(tree:TextureTree, changeType:TextureResourceChangeType, ?page:TextureTreePage, ?entry:TextureTreeEntry, type:String = CHANGE)
	{
		super(type);
		this.tree = tree;
		this.changeType = changeType;
		this.page = page;
		this.entry = entry;
		this.pageId = page != null ? page.id : (entry != null && entry.page != null ? entry.page.id : null);
		this.entryId = entry != null ? entry.id : null;
		this.contentRevision = tree != null ? tree.contentRevision : 0;
		this.layoutRevision = tree != null ? tree.layoutRevision : 0;
	}
}
