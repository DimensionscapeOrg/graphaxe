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
append replacement blocks in a batch. Each model currently has one view notification callback.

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
`getVisibleLinks()` exposes visible link targets to inspection/accessibility adapters.

`followTail` starts enabled. Scrolling away releases it; returning to the bottom enables
it again. `scrollToEnd()` explicitly resumes following appended text.

## Other display objects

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
