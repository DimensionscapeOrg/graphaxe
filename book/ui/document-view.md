# Virtualized rich documents

`gx.ui.DocumentView` displays long, selectable documents using the existing rich text
engine and `ScrollContainer`. It creates textfields only for the viewport and a small
overscan area, and recycles them as the reader scrolls.

```haxe
var document = new gx.ui.document.DocumentModel();
var view = new gx.ui.DocumentView(document);
view.setSize(800, 500);
addChild(view);

document.beginUpdate();
document.appendHtml("A <b>rich</b> paragraph with an <a href='event:details'>action</a>.",
    new gx.text.RichTextFormat("_sans", 14, 0x222222));
document.appendText(largeOutput, new gx.text.RichTextFormat("_typewriter", 13));
document.endUpdate();
view.addEventListener(gx.text.events.TextEvent.LINK, event -> showDetails(event.text));
```

## Data and layout

The model retains plain text and format slices, not textfields. Its append methods split
large inputs into fragments of at most 1024 characters, preferring newline or whitespace
boundaries and keeping surrogate pairs together. Fragment boundaries are presentation
block boundaries: a long paragraph may gain a soft line break, but copying concatenates
continuations without inserting characters. HTML is parsed by Graphaxe's existing parser;
formatting and links survive splitting. Embedded HTML images are not supported here;
use an object block for images or other controls.

A Fenwick height index supports viewport lookup, append, and measured height updates in
O(log n). Off-screen heights are estimates until visited, so the scrollbar's total range
can change as content is measured. The control retains the visible fragment and its local
offset during corrections. Width changes rebuild height estimates in O(n), then remeasure
visible fragments. Normal scrolling does not relayout the full document.

Parsing/loading and model storage scale with the amount of source text. Rendering resources
scale with the viewport, not history length. This is not a disk-backed, unlimited document
store. Batch bulk changes with `beginUpdate` / `endUpdate` to avoid repeated validation.

Configure a block's style before appending it. To replace content, truncate the tail and
append replacement blocks in a batch. To change content in the middle, such as expanding or
collapsing a section, `splice(index, count, blocks)` replaces a range in place: the view
remeasures the new blocks, and selection positions after the range move with it. A splice
rebuilds the height index in O(n). Inserted blocks have the same length limit as appended
ones, so build long text on a scratch model with `appendText` or `appendHtml` and splice in
its blocks. A model notifies one view, so give each `DocumentView` a model of its own.

## Selection and links

The model stores anchor and focus as `{block, offset}` positions using RichTextField's
character indexing. Drag selection crosses fragment boundaries; dragging outside the
viewport autoscrolls. Shift-click extends selection, Control/Command+A selects the entire
document, Control/Command+C copies from the model, and Escape clears selection. Selection
survives renderer recycling, including selections spanning uninstantiated textfields.

The document owns pointer selection and delegates character/caret geometry and selection
painting to RichTextField. It retains the pointer ID until release, cancellation, or removal
from the stage. Clicking an `event:` link dispatches `TextEvent.LINK`; other links follow the
existing RichTextField browser-opening behavior. A selection drag never activates a link.
Links use the existing pointer/hand cursor; ordinary text uses the text cursor.
Right-click a URL for Open Link and Copy Link Address, or an `event:` action for Open
and Copy Link Text. These use Lime's native popup menu where supported and the existing
text menu overlay elsewhere. Opening a menu preserves the document selection; a callback
is ignored if its block was replaced or removed while the menu was open.

Applications can listen for the bubbling `LinkContextMenuEvent.LINK_CONTEXT_MENU` on
either a rich textfield or an ancestor of a document. The event provides `url`, `linkText`,
and mutable `items` (`LinkContextMenuItem` callbacks). Replace the list to supply file
navigation actions, append items, or call `preventDefault()` to supply your own presentation.
Graphaxe does not interpret menu labels or URL payloads as executable commands.
`getVisibleLinks()` exposes visible link targets to inspection/accessibility adapters.

`followTail` starts enabled. Scrolling away releases it; returning to the bottom enables
it again. `scrollToEnd()` explicitly resumes following appended text.

## Other display objects

Selectable documents provide Copy and Select All in their right-click menu.
Use the shared [context menu API](context-menus.md) to add actions, edit the menu
before it opens, or disable menus independently of selection.

Double-click selects a word; triple-click selects the logical line up to its newline
or paragraph boundary. Dragging after either gesture extends by whole words or lines.
Continuation fragments do not break these ranges, including when their renderers
are outside the viewport. Selection scans only the chosen range, without joining
the document history into one string.

An optional `DocumentBlock.objectFactory` supplies an inline object instead of text. Its
measured height contributes to the document. The block's text is its copyable alternative.
Use bounded controls here; a factory that constructs an enormous unvirtualized subtree
can still be expensive.

`decorationFactory` instead adds an overlay to a text fragment without changing its height.
`decorationX`, `decorationY`, and `decorationAlignRight` position it. This suits an action
button beside text. Both layers use the fragment's document position and scroll together.
Factories are lazy; objects and decorations are disposed when recycled and recreated when
visible again. Keep persistent interaction state in your model, not inside those objects.

## Verification

`haxe test-runtime.hxml` covers index correctness, huge paragraphs, formatting and links,
cross-fragment copying, scroll anchoring, tail following, object layers, and a 20,000-block
viewport/append regression. Native consumers should additionally test real pointer and
keyboard events, capture the result, and exercise the native font/rendering path.
